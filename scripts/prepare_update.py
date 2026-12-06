#!/usr/bin/env python3
"""Prepare a signed update from a notarized app. Never uploads or replaces an app."""

import argparse
import base64
import binascii
import html
import plistlib
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import urlsplit


BUNDLE_ID = "kuro-corp.Crunchyflix"
SPARKLE = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"


class ReleaseError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise ReleaseError(message)


def as_build(value):
    require(isinstance(value, str) and re.fullmatch(r"[1-9][0-9]{0,8}", value),
            "CFBundleVersion doit être un entier positif (exemple : 11).")
    return int(value)


def channel_base(value):
    url = urlsplit(value)
    require(url.scheme == "https" and url.hostname and url.username is None and url.password is None
            and not url.query and not url.fragment and not re.search(r"[\s\x00-\x1f?#\\]", value),
            "L’URL de publication doit être une adresse de dossier HTTPS sans identifiants.")
    return value.rstrip("/")


def read_previous_build(path):
    root = ET.parse(path).getroot()
    items = root.findall("./channel/item")
    require(items, "Le flux précédent ne contient aucune version.")
    builds = []
    for item in items:
        enclosure = item.find("enclosure")
        build = item.findtext(SPARKLE + "version")
        alternate = enclosure.get(SPARKLE + "version") if enclosure is not None else None
        require(not (build and alternate and build != alternate), "Versions discordantes dans le flux précédent.")
        builds.append(as_build(build or alternate))
    return max(builds)


def validate_build(info, base, previous):
    require(info.get("CFBundleIdentifier") == BUNDLE_ID, "Identifiant inattendu pour Crunchyflix.app.")
    build = as_build(info.get("CFBundleVersion"))
    require(build > previous, f"Le build {build} doit être strictement supérieur à {previous}.")
    version = info.get("CFBundleShortVersionString")
    require(isinstance(version, str) and re.fullmatch(r"[0-9]+(?:\.[0-9]+){1,2}", version),
            "CFBundleShortVersionString doit avoir le format 1.2 ou 1.2.3.")
    require(info.get("SUFeedURL") == channel_base(base) + "/appcast.xml",
            "Le SUFeedURL du bundle doit correspondre à l’URL de publication suivie de /appcast.xml.")
    try:
        public_key = base64.b64decode(info.get("SUPublicEDKey") or "", validate=True)
    except (binascii.Error, ValueError, TypeError):
        raise ReleaseError("Clé publique Sparkle invalide.") from None
    require(len(public_key) == 32, "Il faut la clé publique Ed25519 du canal (32 octets).")
    for name in ("SUVerifyUpdateBeforeExtraction", "SURequireSignedFeed", "SUEnableInstallerLauncherService"):
        require(info.get(name) is True, f"Clé requise à true : {name}.")
    require(info.get("SUAllowsAutomaticUpdates") is False, "L’installation doit rester soumise à confirmation.")
    return version, build


def run(*command):
    process = subprocess.run(command, capture_output=True, text=True, check=False)
    if process.returncode:
        detail = process.stderr.strip() or process.stdout.strip() or f"code {process.returncode}"
        raise ReleaseError(f"{Path(command[0]).name} : {detail}")
    return process.stdout.strip()


def validate_artifact(app):
    requirement = f'anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and identifier "{BUNDLE_ID}"'
    run("/usr/bin/codesign", "--verify", "--deep", "--strict", str(app))
    run("/usr/bin/codesign", "--verify", "--strict", "-R", requirement, str(app))
    run("/usr/sbin/spctl", "--assess", "--type", "execute", str(app))
    run("/usr/bin/xcrun", "stapler", "validate", str(app))
    framework = app / "Contents/Frameworks/Sparkle.framework"
    require(framework.is_dir() and any(framework.glob("Versions/*/XPCServices/Installer.xpc")),
            "Le framework Sparkle et Installer.xpc doivent être intégrés à l’app.")


def prepare(args):
    app = args.app.resolve(strict=True)
    require(app.name == "Crunchyflix.app" and app.is_dir(), "Donner le bundle Crunchyflix.app exporté.")
    output = args.output.absolute()
    require(not output.exists() and not output.is_symlink() and output.parent.is_dir(),
            "Choisir un nouveau dossier de sortie dans un dossier existant.")
    base = channel_base(args.base_url)
    with (app / "Contents/Info.plist").open("rb") as file:
        info = plistlib.load(file)
    previous = read_previous_build(args.previous_appcast) if args.previous_appcast else 1
    version, build = validate_build(info, base, previous)
    validate_artifact(app)

    tools = args.tools.resolve(strict=True)
    keychain = ("--account", args.account)
    expected_key = run(str(tools / "generate_keys"), *keychain, "-p")
    require(expected_key == info["SUPublicEDKey"], "La clé de signature du trousseau ne correspond pas au bundle.")
    if args.previous_appcast:
        run(str(tools / "sign_update"), *keychain, "--verify", str(args.previous_appcast.resolve()))
    notes = args.notes.read_text(encoding="utf-8").strip()
    require(notes, "Les notes de mise à jour sont vides.")

    with tempfile.TemporaryDirectory(prefix=".crunchyflix-update-", dir=output.parent) as temp:
        stage = Path(temp)
        archive = stage / f"Crunchyflix-{version}-{build}.zip"
        appcast = stage / "appcast.xml"
        run("/usr/bin/ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(app), str(archive))
        archive.with_suffix(".html").write_text(f"<p>{html.escape(notes).replace(chr(10), '<br>')}</p>", encoding="utf-8")
        run(str(tools / "generate_appcast"), *keychain, "--download-url-prefix", base + "/",
            "--embed-release-notes", "--maximum-deltas", "0", "-o", str(appcast), str(stage))
        run(str(tools / "sign_update"), *keychain, "--verify", str(appcast))
        item = ET.parse(appcast).getroot().find("./channel/item")
        require(item is not None and read_previous_build(appcast) == build, "Le flux généré ne correspond pas au build.")
        enclosure = item.find("enclosure")
        require(enclosure is not None and enclosure.get("url") == base + "/" + archive.name
                and enclosure.get("length") == str(archive.stat().st_size), "Archive inattendue dans le flux généré.")
        signature = enclosure.get(SPARKLE + "edSignature")
        require(signature, "Archive non signée dans le flux généré.")
        run(str(tools / "sign_update"), *keychain, "--verify", str(archive), signature)
        output.mkdir()
        archive.rename(output / archive.name)
        appcast.rename(output / appcast.name)
    print(f"Version {version} ({build}) prête dans {output}. Aucun fichier n’a été publié.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, required=True, help="Crunchyflix.app signée, notarisée et agrafée")
    parser.add_argument("--tools", type=Path, required=True, help="dossier bin de la version de Sparkle intégrée")
    parser.add_argument("--base-url", required=True, help="dossier HTTPS du canal (sans /appcast.xml)")
    parser.add_argument("--notes", type=Path, required=True, help="notes de version en texte UTF-8")
    parser.add_argument("--output", type=Path, required=True, help="dossier de sortie neuf")
    parser.add_argument("--account", default="crunchyflix-release", help="nom du compte Sparkle dans le trousseau")
    baseline = parser.add_mutually_exclusive_group(required=True)
    baseline.add_argument("--first-release", action="store_true", help="premier flux ; référence : build historique 1")
    baseline.add_argument("--previous-appcast", type=Path, help="copie exacte du dernier appcast signé et publié")
    try:
        prepare(parser.parse_args())
    except (OSError, ValueError, ET.ParseError) as error:
        print(f"Mise à jour non préparée : {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
