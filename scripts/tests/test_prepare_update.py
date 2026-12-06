import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from prepare_update import ReleaseError, read_previous_build, validate_build, validate_artifact

BASE = "https://releases.example.test/macos"
KEY = "KioqKioqKioqKioqKioqKioqKioqKioqKioqKioqKio="


def bundle_info(**changes):
    info = {
        "CFBundleIdentifier": "kuro-corp.Crunchyflix", "CFBundleShortVersionString": "1.1.0",
        "CFBundleVersion": "11", "SUFeedURL": BASE + "/appcast.xml", "SUPublicEDKey": KEY,
        "SUEnableInstallerLauncherService": True, "SUVerifyUpdateBeforeExtraction": True,
        "SURequireSignedFeed": True, "SUAllowsAutomaticUpdates": False,
    }
    return info | changes


class PrepareUpdateTests(unittest.TestCase):
    def test_build_numbers_are_numeric_and_increase(self):
        self.assertEqual(validate_build(bundle_info(), BASE, 9), ("1.1.0", 11))
        for build in ("9", "10", "11.1", "../../output"):
            with self.subTest(build=build), self.assertRaises(ReleaseError):
                validate_build(bundle_info(CFBundleVersion=build), BASE, 10)

    def test_another_app_cannot_be_packaged(self):
        with self.assertRaises(ReleaseError):
            validate_build(bundle_info(CFBundleIdentifier="example.other"), BASE, 10)

    def test_archive_cannot_point_to_another_channel(self):
        with self.assertRaises(ReleaseError):
            validate_build(bundle_info(SUFeedURL="https://elsewhere.test/appcast.xml"), BASE, 10)
        with self.assertRaises(ReleaseError):
            validate_build(bundle_info(), "http://releases.example.test/macos", 10)

    def test_required_security_configuration(self):
        for key in ("SUPublicEDKey", "SUEnableInstallerLauncherService", "SUVerifyUpdateBeforeExtraction", "SURequireSignedFeed", "SUAllowsAutomaticUpdates"):
            with self.subTest(key=key), self.assertRaises(ReleaseError):
                validate_build(bundle_info(**{key: None}), BASE, 10)

    def test_previous_feed_considers_all_items(self):
        doc = """<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
            <item><enclosure sparkle:version="10" /></item>
            <item><sparkle:version>12</sparkle:version><enclosure /></item>
            <item><sparkle:version>9</sparkle:version><enclosure /></item>
            </channel></rss>"""
        with tempfile.TemporaryDirectory() as temp:
            file = Path(temp, "appcast.xml")
            file.write_text(doc, encoding="utf-8")
            self.assertEqual(read_previous_build(file), 12)
            file.write_text(doc.replace('sparkle:version="10"', 'sparkle:version="v10"'), encoding="utf-8")
            with self.assertRaises(ReleaseError):
                read_previous_build(file)

    @unittest.skipUnless(sys.platform == "darwin", "uses Apple codesign")
    def test_unsigned_app_is_refused(self):
        with tempfile.TemporaryDirectory() as temp:
            app = Path(temp, "Crunchyflix.app")
            app.mkdir()
            with self.assertRaisesRegex(ReleaseError, "codesign"):
                validate_artifact(app)


if __name__ == "__main__":
    unittest.main()
