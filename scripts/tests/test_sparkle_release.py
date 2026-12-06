import base64
import importlib.util
import plistlib
import shutil
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path


MODULE = Path(__file__).resolve().parents[1] / 'prepare_sparkle_release.py'
SPEC = importlib.util.spec_from_file_location('prepare_sparkle_release', MODULE)
release = importlib.util.module_from_spec(SPEC)
if MODULE.exists():
    SPEC.loader.exec_module(release)


def openssl_3_available():
    return shutil.which('openssl') and subprocess.check_output(['openssl', 'version'], text=True).startswith('OpenSSL 3.')


@unittest.skipUnless(openssl_3_available(), 'OpenSSL 3 requis pour la signature sur le NAS')
class SparkleReleaseTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.key = self.root / 'private.pem'
        subprocess.run(['openssl', 'genpkey', '-algorithm', 'ED25519', '-out', self.key], check=True)
        self.key.chmod(0o600)

    def test_signed_appcast_validates_and_rejects_tampering(self):
        self.assertTrue(hasattr(release, 'sign_feed'))
        payload = self.root / 'unsigned.xml'
        payload.write_bytes(b'<?xml version="1.0"?><rss><channel/></rss>\n')
        signed = release.sign_feed(payload, self.key)
        self.assertIn(b'<!-- sparkle-signatures:\nedSignature: ', signed)
        self.assertEqual(release.verify_feed(signed, self.key), payload.read_bytes())
        with self.assertRaisesRegex(ValueError, 'Signature'):
            release.verify_feed(signed.replace(b'<channel/>', b'<changed/>'), self.key)

    def test_packaging_refuses_wrong_key_or_non_increasing_build(self):
        self.assertTrue(hasattr(release, 'read_build'))
        public_key = release.public_key(self.key)
        repo = 'example/media-app'
        plist = {'CFBundleIdentifier': 'kuro-corp.Crunchyflix',
                 'CFBundleVersion': '4', 'CFBundleShortVersionString': '1.1.2',
                 'LSMinimumSystemVersion': '26.0', 'SURequireSignedFeed': True,
                 'SUVerifyUpdateBeforeExtraction': True, 'SUAllowsAutomaticUpdates': False,
                 'SUEnableInstallerLauncherService': True,
                 'SUFeedURL': f'https://github.com/{repo}/releases/latest/download/appcast.xml',
                 'SUPublicEDKey': public_key}
        archive = self.root / 'Crunchyflix-1.1.2-4.zip'
        with zipfile.ZipFile(archive, 'w') as bundle:
            bundle.writestr('Crunchyflix.app/Contents/Info.plist', plistlib.dumps(plist))
        self.assertEqual(release.read_build(archive, repo, public_key, 3), ('1.1.2', 4, '26.0'))
        with self.assertRaisesRegex(ValueError, 'strictement'):
            release.read_build(archive, repo, public_key, 4)
        with self.assertRaisesRegex(ValueError, 'clé publique'):
            release.read_build(archive, repo, base64.b64encode(b'0' * 32).decode(), 3)
