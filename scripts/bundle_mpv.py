#!/usr/bin/env python3
"""Relocate the Homebrew mpv dependency graph into an arm64 macOS app before signing."""

import argparse
import os
import plistlib
import re
import shutil
import stat
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path


LOAD = {"LC_LOAD_DYLIB", "LC_LOAD_WEAK_DYLIB", "LC_REEXPORT_DYLIB", "LC_LOAD_UPWARD_DYLIB", "LC_LAZY_LOAD_DYLIB"}
SYSTEM = ("/System/Library/", "/usr/lib/")
NAME = re.compile(r"[A-Za-z0-9._+-]+\.dylib\Z")
MPV = re.compile(r"libmpv(?:\.\d+)*\.dylib\Z")


def version(text):
    if not re.fullmatch(r"\d+(?:\.\d+){0,2}", text):
        raise ValueError(f"Version macOS invalide : {text}")
    parts = tuple(map(int, text.split(".")))
    return parts + (0,) * (3 - len(parts))


@dataclass(frozen=True)
class MachO:
    loads: tuple
    rpaths: tuple
    minimum: tuple


def parse_commands(text):
    loads, rpaths, minimums = [], [], []
    for block in re.split(r"^Load command \d+\s*$", text, flags=re.M)[1:]:
        command = re.search(r"^\s*cmd\s+(LC_\w+)\s*$", block, re.M)
        if command is None:
            continue
        cmd = command[1]
        if cmd in LOAD or cmd == "LC_RPATH":
            key = "name" if cmd in LOAD else "path"
            value = re.search(rf"^\s*{key}\s+(.+?) \(offset \d+\)$", block, re.M)
            if value is None:
                raise ValueError(f"Commande Mach-O illisible : {cmd}")
            (loads if cmd in LOAD else rpaths).append(value[1])
        elif cmd in {"LC_BUILD_VERSION", "LC_VERSION_MIN_MACOSX"}:
            if cmd == "LC_BUILD_VERSION":
                platform = re.search(r"^\s*platform\s+(\S+)", block, re.M)
                if platform is None or platform[1].lower() not in {"1", "macos"}:
                    raise ValueError("La plateforme du binaire doit être macOS.")
            value = re.search(r"^\s*(?:minos|version)\s+(\S+)", block, re.M)
            if value is None:
                raise ValueError("Version minimale Mach-O illisible.")
            minimums.append(version(value[1]))
    if len(minimums) != 1:
        raise ValueError("Une seule version minimale macOS est attendue par binaire arm64.")
    return MachO(tuple(loads), tuple(rpaths), minimums[0])


def check_minimum(path, image, minimum):
    if image.minimum > minimum:
        pretty = lambda v: ".".join(map(str, v))
        raise ValueError(f"{path.name} a une version minimale macOS {pretty(image.minimum)}, "
                         f"supérieure à celle annoncée par l’app ({pretty(minimum)}).")


def expand(name, loader, executable):
    for prefix, root in (("@loader_path/", loader.parent), ("@executable_path/", executable.parent)):
        if name.startswith(prefix):
            return root / name.removeprefix(prefix)
    return Path(name) if name.startswith("/") else None


def resolve(name, loader, executable, frames, brew):
    direct = expand(name, loader, executable)
    paths = [direct] if direct is not None else []
    if name.startswith("@rpath/"):
        for origin, rpath in frames:
            parent = expand(rpath, origin, executable)
            if parent is not None:
                paths.append(parent / name.removeprefix("@rpath/"))
    for path in paths:
        if path.is_file():
            actual = path.resolve(strict=True)
            if not actual.is_relative_to(brew):
                raise ValueError(f"Dépendance extérieure à Homebrew : {name}")
            return actual
    raise ValueError(f"Introuvable : {name} (chargée par {loader.name})")


@dataclass
class LinkPlan:
    copies: dict = field(default_factory=dict)
    changes: dict = field(default_factory=dict)
    rpaths: dict = field(default_factory=dict)


def plan_mpv(exe, brew, minimum, read):
    brew = brew.resolve(strict=True)
    main = read(exe)
    check_minimum(exe, main, minimum)
    direct = tuple(name for name in main.loads if MPV.fullmatch(Path(name).name))
    if len(direct) != 1:
        raise ValueError("L’exécutable doit référencer une seule bibliothèque libmpv.")
    plan, visited = LinkPlan(), set()

    def collect(loader, names, frames, destination):
        # Each bundled load name is emitted once, as dyld loads it.
        for ref in names:
            if ref.startswith(SYSTEM):
                continue
            name = Path(ref).name
            if not NAME.fullmatch(name):
                raise ValueError(f"Nom de bibliothèque invalide : {ref}")
            original = resolve(ref, loader, exe, frames, brew)
            if name in plan.copies and plan.copies[name] != original:
                raise ValueError(f"Deux bibliothèques portent le nom {name}.")
            plan.copies[name] = original
            rewrite = ("@executable_path/../Frameworks/" if loader == exe else "@loader_path/") + name
            if rewrite != ref:
                plan.changes.setdefault(destination, {})[ref] = rewrite
            if name in visited:
                continue
            visited.add(name)
            image = read(original)
            check_minimum(original, image, minimum)
            plan.rpaths[Path(name)] = image.rpaths
            collect(original, image.loads, [(original, p) for p in image.rpaths] + frames, Path(name))

    collect(exe, direct, [(exe, p) for p in main.rpaths], exe)
    return plan


def inspect(image):
    subprocess.run(["/usr/bin/lipo", str(image), "-verify_arch", "arm64"], check=True)
    return parse_commands(subprocess.check_output(["/usr/bin/otool", "-arch", "arm64", "-l", str(image)], text=True))


def patch(image, args):
    if not args:
        return
    image.chmod(image.stat().st_mode | stat.S_IWUSR)
    subprocess.run(["/usr/bin/install_name_tool", *args, str(image)], check=True)


def audit_bundle(app, minimum):
    magic = {bytes.fromhex(m) for m in ("feedface", "cefaedfe", "feedfacf", "cffaedfe", "cafebabe", "bebafeca", "cafebabf", "bfbafeca")}
    for path in app.rglob("*"):
        if path.is_symlink():
            if not path.resolve(strict=True).is_relative_to(app):
                raise ValueError(f"Lien extérieur à l’application : {path.relative_to(app)}")
        elif path.is_file():
            with path.open("rb") as f:
                if f.read(4) not in magic:
                    continue
            image = inspect(path)
            check_minimum(path, image, minimum)
            for name in (*image.loads, *image.rpaths):
                if name.startswith(("@loader_path/", "@executable_path/", "@rpath/", *SYSTEM)):
                    continue
                raise ValueError(f"Liaison non autonome dans {path.name} : {name}")


def bundle(app, brew):
    app = app.resolve(strict=True)
    with (app / "Contents/Info.plist").open("rb") as f:
        config = plistlib.load(f)
    if config.get("CFBundleIdentifier") != "kuro-corp.Crunchyflix" or config.get("CFBundleExecutable") != "Crunchyflix":
        raise ValueError("Le bundle n’est pas Crunchyflix.app.")
    minimum = version(config["LSMinimumSystemVersion"])
    exe = app / "Contents/MacOS/Crunchyflix"
    frameworks = app / "Contents/Frameworks"
    plan = plan_mpv(exe, brew, minimum, inspect)
    frameworks.mkdir(exist_ok=True)
    for name in plan.copies:
        target = frameworks / name
        if os.path.lexists(target):
            raise ValueError(f"Le bundle contient déjà {name}.")
    for name, original in plan.copies.items():
        target = frameworks / name
        shutil.copy2(original, target)
        args = ["-id", "@rpath/" + name]
        for original_rpath in set(plan.rpaths[Path(name)]):
            args += ["-delete_rpath", original_rpath]
        for old, new in plan.changes.get(Path(name), {}).items():
            args += ["-change", old, new]
        patch(target, args)
    flags = []
    for path in set(inspect(exe).rpaths):
        if path.startswith(str(brew) + "/"):
            flags += ["-delete_rpath", path]
    for old, new in plan.changes.get(exe, {}).items():
        flags += ["-change", old, new]
    patch(exe, flags)
    audit_bundle(app, minimum)
    print(f"libmpv : {len(plan.copies)} bibliothèques copiées, audit des liens terminé.")


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--app", type=Path, required=True)
    args.add_argument("--brew-prefix", type=Path, required=True)
    config = args.parse_args()
    try:
        bundle(config.app, config.brew_prefix)
    except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Bundle non autonome : {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
