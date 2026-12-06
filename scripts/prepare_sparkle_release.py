#!/usr/bin/env python3
"""Sign a GitHub-built Crunchyflix test release on the NAS. Never uploads files."""

import argparse
import base64
import hashlib
import os
import plistlib
import re
import shutil
import stat
import subprocess
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path


NAMESPACE = 'http://www.andymatuschak.org/xml-namespaces/sparkle'
SPARKLE = '{' + NAMESPACE + '}'
ET.register_namespace('sparkle', NAMESPACE)
BUNDLE_ID = 'kuro-corp.Crunchyflix'
SIGNATURE = re.compile(rb'<!-- sparkle-signatures:\nedSignature: ([A-Za-z0-9+/]{86}==)\nlength: ([0-9]+)\n-->\n\Z')


def require(condition, message):
    if not condition:
        raise ValueError(message)


def run_openssl(*args):
    result = subprocess.run(['openssl', *args], capture_output=True, check=False)
    require(result.returncode == 0, 'Signature ou opération Ed25519 OpenSSL invalide.')
    return result.stdout


def public_key(key):
    der = run_openssl('pkey', '-in', key, '-pubout', '-outform', 'DER')
    # DER SubjectPublicKeyInfo for RFC 8410 id-Ed25519 + 32 raw key bytes.
    prefix = bytes.fromhex('302a300506032b6570032100')
    require(der.startswith(prefix) and len(der) == len(prefix) + 32, 'Clé Ed25519 requise.')
    return base64.b64encode(der[len(prefix):]).decode('ascii')


def file_signature(file, key):
    signature = run_openssl('pkeyutl', '-sign', '-inkey', key, '-rawin', '-in', file)
    require(len(signature) == 64, 'Signature Ed25519 inattendue.')
    return signature


def verify_signature(file, signature, key, work):
    public = work / 'public.pem'
    public.write_bytes(run_openssl('pkey', '-in', key, '-pubout'))
    signature_file = work / 'signature.bin'
    signature_file.write_bytes(signature)
    run_openssl('pkeyutl', '-verify', '-pubin', '-inkey', public, '-rawin', '-in', file, '-sigfile', signature_file)


def sign_feed(file, key):
    payload = file.read_bytes()
    require(payload.endswith(b'\n') and SIGNATURE.search(payload) is None, 'Flux non signé terminé par un retour de ligne requis.')
    signature = base64.b64encode(file_signature(file, key)).decode('ascii')
    block = f'<!-- sparkle-signatures:\nedSignature: {signature}\nlength: {len(payload)}\n-->\n'
    return payload + block.encode('ascii')


def verify_feed(signed, key):
    match = SIGNATURE.search(signed)
    require(match is not None, 'Signature du flux manquante ou illisible.')
    payload = signed[:match.start()]
    require(int(match[2]) == len(payload), 'Signature du flux : longueur incorrecte.')
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        content = work / 'feed.xml'
        content.write_bytes(payload)
        verify_signature(content, base64.b64decode(match[1], validate=True), key, work)
    return payload


def positive_build(value):
    require(isinstance(value, str) and re.fullmatch(r'[1-9][0-9]{0,8}', value), 'Numéro de build invalide.')
    return int(value)


def feed_url(repo):
    return f'https://github.com/{repo}/releases/latest/download/appcast.xml'


def read_build(archive, repo, expected_key, previous):
    with zipfile.ZipFile(archive) as package:
        plists = [p for p in package.infolist() if p.filename == 'Crunchyflix.app/Contents/Info.plist']
        require(len(plists) == 1 and plists[0].file_size < 1_000_000, 'Info.plist absent, ambigu ou trop grand.')
        info = plistlib.loads(package.read(plists[0]))
    require(info.get('CFBundleIdentifier') == BUNDLE_ID, 'Identifiant d’application inattendu.')
    version = info.get('CFBundleShortVersionString')
    require(isinstance(version, str) and re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', version), 'Version invalide.')
    build = positive_build(info.get('CFBundleVersion'))
    require(build > previous, f'Le build {build} doit être strictement supérieur à {previous}.')
    require(archive.name == f'Crunchyflix-{version}-{build}.zip', 'Nom du ZIP incohérent.')
    require(info.get('SUPublicEDKey') == expected_key, 'La clé publique embarquée ne correspond pas au NAS.')
    require(info.get('SUFeedURL') == feed_url(repo), 'URL du flux embarquée incohérente.')
    for flag in ('SURequireSignedFeed', 'SUVerifyUpdateBeforeExtraction', 'SUEnableInstallerLauncherService'):
        require(info.get(flag) is True, f'Configuration Sparkle invalide : {flag}.')
    require(info.get('SUAllowsAutomaticUpdates') is False, 'La confirmation d’installation doit être conservée.')
    minimum = info.get('LSMinimumSystemVersion')
    require(isinstance(minimum, str) and re.fullmatch(r'[0-9]+\.[0-9]+(?:\.[0-9]+)?', minimum), 'macOS minimum absent du bundle.')
    return version, build, minimum


def sha(file):
    with file.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def prepare(args):
    require(re.fullmatch(r'[A-Za-z0-9-]+/[A-Za-z0-9_][A-Za-z0-9_.-]*', args.repo), 'Dépôt GitHub invalide.')
    key = args.key.absolute()
    require(key.is_file() and not key.is_symlink() and key.stat().st_uid == os.getuid()
            and stat.S_IMODE(key.stat().st_mode) == 0o600, 'Clé privée du NAS attendue, permission 600.')
    pub = public_key(key)
    source = args.artifact.resolve(strict=True)
    target = args.output.absolute()
    require(not os.path.lexists(target) and target.parent.is_dir(), 'Un nouveau dossier de sortie est requis.')
    archives = list(source.glob('Crunchyflix-*.zip'))
    require(len(archives) == 1, 'Un ZIP de mise à jour est requis.')
    previous = 3  # last public test artifact before the Sparkle channel was configured
    if args.previous_appcast:
        old = ET.fromstring(verify_feed(args.previous_appcast.read_bytes(), key))
        require(old.findtext('./channel/link') == feed_url(args.repo), 'Flux précédent d’un autre canal.')
        previous = max(positive_build(el.text) for el in old.findall(f'./channel/item/{SPARKLE}version'))
    version, build, minimum = read_build(archives[0], args.repo, pub, previous)
    dmg = source / f'Crunchyflix-{version}-test-arm64.dmg'
    files = (archives[0], dmg)
    require(all(p.is_file() and not p.is_symlink() for p in files), 'Fichiers du build manquants.')
    expected = {}
    for line in (source / 'SHA256SUMS').read_text(encoding='ascii').splitlines():
        match = re.fullmatch(r'([0-9a-f]{64})  (?:\./)?([A-Za-z0-9.-]+)', line)
        require(match is not None and match[2] not in expected, 'SHA256SUMS indisponible ou ambigu.')
        expected[match[2]] = match[1]
    require(set(expected) == {p.name for p in files}, 'Le manifeste ne couvre pas exactement le DMG et le ZIP.')
    notes = args.notes.read_text().strip()
    require(0 < len(notes) <= 5000, 'Les notes doivent contenir entre 1 et 5 000 caractères.')
    require(args.tag == f'v{version}', 'Étiquette de release inattendue.')
    with tempfile.TemporaryDirectory(dir=target.parent) as directory:
        work = Path(directory)
        stage = work / 'publish'
        stage.mkdir()
        for p in files:
            copy = stage / p.name
            shutil.copyfile(p, copy)
            require(sha(copy) == expected[p.name], f'Empreinte invalide : {p.name}.')
        archive = stage / archives[0].name
        signature = file_signature(archive, key)
        verify_signature(archive, signature, key, work)
        root = ET.Element('rss', {'version': '2.0'})
        channel = ET.SubElement(root, 'channel')
        ET.SubElement(channel, 'title').text = 'Crunchyflix'
        ET.SubElement(channel, 'link').text = feed_url(args.repo)
        item = ET.SubElement(channel, 'item')
        ET.SubElement(item, 'title').text = f'Crunchyflix {version}'
        ET.SubElement(item, 'description').text = notes
        ET.SubElement(item, SPARKLE + 'version').text = str(build)
        ET.SubElement(item, SPARKLE + 'shortVersionString').text = version
        ET.SubElement(item, SPARKLE + 'minimumSystemVersion').text = minimum
        ET.SubElement(item, 'enclosure', {
            'url': f'https://github.com/{args.repo}/releases/download/{args.tag}/{archive.name}',
            'length': str(archive.stat().st_size), 'type': 'application/octet-stream',
            SPARKLE + 'edSignature': base64.b64encode(signature).decode('ascii'),
        })
        unsigned = work / 'unsigned.xml'
        unsigned.write_bytes(ET.tostring(root, encoding='utf-8', xml_declaration=True) + b'\n')
        signed = sign_feed(unsigned, key)
        require(verify_feed(signed, key) == unsigned.read_bytes(), 'Vérification du flux signé impossible.')
        (stage / 'appcast.xml').write_bytes(signed)
        (stage / 'SHA256SUMS').write_text(''.join(f'{sha(p)}  {p.name}\n' for p in sorted(stage.iterdir())), encoding='ascii')
        stage.rename(target)
    print(f'Crunchyflix {version} (build {build}) prêt : DMG, ZIP et flux signés vérifiés localement. Rien n’a été publié.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', required=True)
    parser.add_argument('--tag', required=True)
    for name in ('key', 'artifact', 'output', 'notes'):
        parser.add_argument('--' + name, type=Path, required=True)
    baseline = parser.add_mutually_exclusive_group(required=True)
    baseline.add_argument('--first-release', action='store_true')
    baseline.add_argument('--previous-appcast', type=Path)
    try:
        prepare(parser.parse_args())
    except (OSError, ValueError, zipfile.BadZipFile, ET.ParseError) as error:
        parser.exit(1, f'Mise à jour non préparée : {error}\n')


if __name__ == '__main__':
    main()
