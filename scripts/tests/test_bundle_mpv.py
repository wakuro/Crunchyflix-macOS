import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path


MODULE = Path(__file__).resolve().parents[1] / "bundle_mpv.py"
spec = importlib.util.spec_from_file_location("bundle_mpv", MODULE)
mpv = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = mpv
if MODULE.exists():
    spec.loader.exec_module(mpv)


class BundleMpVTests(unittest.TestCase):
    def test_extracts_min_version_rpaths_and_loads(self):
        text = """Crunchyflix:
Load command 1
      cmd LC_LOAD_DYLIB
     name @rpath/libmpv.2.dylib (offset 24)
Load command 2
      cmd LC_LOAD_WEAK_DYLIB
     name /usr/lib/libSystem.B.dylib (offset 24)
Load command 3
      cmd LC_RPATH
     path @loader_path/../Frameworks (offset 12)
Load command 4
      cmd LC_BUILD_VERSION
 platform 1
    minos 14.0
"""
        parse = getattr(mpv, "parse_commands", None)
        self.assertIsNotNone(parse, "le script doit lire les dépendances et la version minimale")
        self.assertEqual(parse(text).loads, ("@rpath/libmpv.2.dylib", "/usr/lib/libSystem.B.dylib"))
        self.assertEqual(parse(text).rpaths, ("@loader_path/../Frameworks",))
        self.assertEqual(parse(text).minimum, (14, 0, 0))

    def test_plans_transitive_rewrites_and_keeps_system_libraries(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            brew = root / "brew"
            brew.mkdir()
            exe = root / "Crunchyflix"
            player = brew / "libmpv.2.dylib"
            decoder = brew / "libavcodec.62.dylib"
            for path in (exe, player, decoder):
                path.touch()
            info = getattr(mpv, "MachO", None)
            self.assertIsNotNone(info, "le script doit planifier la fermeture transitive")
            images = {
                exe: info((str(player),), (), (14, 0, 0)),
                player: info(("@rpath/libavcodec.62.dylib",), (str(brew),), (13, 0, 0)),
                decoder: info(("/usr/lib/libSystem.B.dylib",), (), (13, 0, 0)),
            }
            plan = mpv.plan_mpv(exe, brew, (14, 0, 0), images.__getitem__)
            self.assertEqual(set(plan.copies), {player.name, decoder.name})
            self.assertEqual(plan.changes[exe], {str(player): "@executable_path/../Frameworks/libmpv.2.dylib"})
            self.assertEqual(plan.changes[Path(player.name)], {"@rpath/libavcodec.62.dylib": "@loader_path/libavcodec.62.dylib"})
            self.assertNotIn(Path(decoder.name), plan.changes)

    def test_refuses_missing_or_unsupported_libs(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            exe = root / "Crunchyflix"
            player = root / "libmpv.2.dylib"
            exe.touch()
            info = getattr(mpv, "MachO", None)
            self.assertIsNotNone(info, "le script doit détecter les dépendances manquantes")
            images = {exe: info((str(player),), (), (14, 0, 0))}
            with self.assertRaisesRegex(ValueError, "Introuvable"):
                mpv.plan_mpv(exe, root, (14, 0, 0), images.__getitem__)
            player.touch()
            images[player] = info((), (), (15, 0, 0))
            with self.assertRaisesRegex(ValueError, "version minimale"):
                mpv.plan_mpv(exe, root, (14, 0, 0), images.__getitem__)
