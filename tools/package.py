"""Packs a release for players: nothing to compile, no game files inside.

    python3 tools/package.py            (or: make package,
                                         tools\\build-windows.ps1 package)

Run the recompile step first. It writes dist/gwgrecomp-v<version>-windows-x64.zip
or dist/gwgrecomp-v<version>-linux-x86_64.tar.gz with the launcher, the game
program, the translated game code (the module the recompile built), Dolphin's
Sys data, our default settings and the licenses.

The player unpacks it, starts gwgrecomp and picks their own disc image once.
The disc's files are never packed: anything that looks like one, and settings,
saves, logs and Lossless.dll, stop the packing.
"""
import os
import platform
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "build" / "moderngekko"
DIST = ROOT / "dist"
GAME_ID = "RGLE7D"
WINDOWS = platform.system() == "Windows"

# Never in a release: game files, the player's own things, other people's.
FORBIDDEN = re.compile(
    r"(\.(iso|rvz|wbfs|wia|gcz|ciso|dol|rel|tpl|brsar|kraw|sav|pdb|dmp|log)$"
    r"|(^|/)(lossless[^/]*|portable\.txt|config\.ini|default-game\.txt|leaderboard\.ini)$"
    r"|^(user|game|games|modules|music)/)", re.IGNORECASE)

README = """Geometry Wars: Galaxies Recompiled {version}

1. Start {launcher}.
2. Pick your own disc image of Geometry Wars: Galaxies (USA), {game_id}
   (ISO, RVZ or WBFS), or put it in this folder first and it is found by
   itself. Its files are unpacked once; after that, Play starts the game.

{needs}

No game files are included: you need your own dump of the disc.
Settings, saves and logs go in the "user" folder here.
Start + Select on the controller, or F10, opens the menu in the game.

Source code and help: https://github.com/wootbeer/gwgrecomp
Unofficial, and not affiliated with the rights holders. The program is free
software under the GPL version 3 (COPYING); see licenses/ for the parts it
is built from.
"""


NEEDS_WINDOWS = """Nothing else needs installing: the C++ runtime is in this folder. It needs
64-bit Windows 10 (1903) or 11 and an up-to-date graphics driver."""
NEEDS_LINUX = """Nothing else needs installing on a desktop Linux from 2024 on, or an up-to-date Steam Deck.
It needs glibc {glibc} or newer (Ubuntu 24.04, Debian 13, Fedora 39 and later)
and a Vulkan driver, which comes with the graphics driver."""


def newest_module():
    active = ROOT / "modules" / GAME_ID / "active-module.txt"
    if not active.is_file():
        sys.exit("error: no recompiled game yet; run the recompile step first")
    module = Path(active.read_text(encoding="utf-8-sig").splitlines()[0].strip())
    module = module if module.is_absolute() else ROOT / module
    if not module.is_file():
        sys.exit(f"error: {module} is gone; run the recompile step again")
    return module


def runtime_dlls():
    """The C++ runtime, so players needn't install Microsoft's package."""
    redist = os.environ.get("VCToolsRedistDir")
    found = sorted(Path(redist).glob("x64/Microsoft.VC*.CRT/*.dll")) if redist else []
    if not found:
        print("WARNING: Visual C++'s redistributable DLLs weren't found: players need Microsoft's "
              "Visual C++ Redistributable installed")
    return found


def imported_dlls(path):
    """Windows: the DLLs a program or DLL names, those loaded late included."""
    data = path.read_bytes()
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    if data[:2] != b"MZ" or data[pe:pe + 4] != b"PE\0\0":
        sys.exit(f"error: {path} is not a Windows program")
    count, optional = struct.unpack_from("<H", data, pe + 6)[0], struct.unpack_from("<H", data, pe + 20)[0]
    head = pe + 24
    directories = head + (112 if struct.unpack_from("<H", data, head)[0] == 0x20B else 96)
    sections = [struct.unpack_from("<IIII", data, head + optional + 40 * i + 8) for i in range(count)]

    def at(rva):
        for size, start, raw_size, raw in sections:
            if start <= rva < start + max(size, raw_size):
                return rva - start + raw
        sys.exit(f"error: {path.name}: its list of DLLs can't be read")

    names = set()
    for index, entry, field in ((1, 20, 12), (13, 32, 4)):  # imports, delayed imports
        rva = struct.unpack_from("<I", data, directories + 8 * index)[0]
        offset = at(rva) if rva else 0
        while rva and (name := struct.unpack_from("<I", data, offset + field)[0]):
            start = at(name)
            names.add(data[start:data.index(b"\0", start)].decode("ascii").lower())
            offset += entry
    return names


# Not part of Windows, though a PC with games or compilers often has them.
NOT_WINDOWS = re.compile(r"^(msvc[pr]\d|vcruntime|vccorlib|concrt|vcomp|mfc|atl\d|ucrtbased|libomp|clang_rt"
                         r"|d3dx|xinput1_3|xaudio2_[0-7]\.|x3daudio|openal|sdl)")


def check_dlls(paths):
    """Windows: every DLL is packed or comes with Windows itself."""
    packed = {p.name.lower() for p in paths}
    system = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32"
    others = set()
    for path in paths:
        for dll in sorted(imported_dlls(path) - packed):
            part_of_windows = dll.startswith(("api-ms-win-", "ext-ms-")) or (system / dll).is_file()
            if NOT_WINDOWS.match(dll) or not part_of_windows:
                sys.exit(f"error: {path.name} needs {dll}, which isn't packed and doesn't come with Windows")
            others.add(dll)
    print("packed DLLs: " + ", ".join(sorted(n for n in packed if n.endswith(".dll"))))
    print("from Windows itself: " + ", ".join(sorted(others)))


def tree(folder, name):
    return [(p, f"{name}/{p.relative_to(folder).as_posix()}")
            for p in sorted(folder.rglob("*")) if p.is_file()]


def stripped(path, work):
    """Linux: without the symbols, which stay in the build folder."""
    out = work / path.name
    shutil.copy2(path, out)
    subprocess.run(["strip", "--strip-unneeded", str(out)], check=True)
    return out


# What every desktop Linux (and SteamOS) has: the C and C++ libraries, the
# window system, sound and the graphics driver's loader.
SYSTEM_LIBS = re.compile(
    r"^(ld-linux.*|lib(c|m|dl|rt|pthread|gcc_s|stdc\+\+|asound|pulse|udev|EGL|GL|X11|Xi|Xrandr|Xext"
    r"|wayland-client|wayland-cursor|wayland-egl|xkbcommon))\.so[.0-9]*$")
# Not on every one: goes along in lib/, where the programs look first.
OWN_LIBS = re.compile(r"^libbluetooth\.so[.0-9]*$")


def needed_libs(paths):
    """Linux: the libraries to pack. One of neither kind stops the packing."""
    found = {}
    for path in paths:
        text = subprocess.run(["objdump", "-p", str(path)], capture_output=True, text=True, check=True).stdout
        where = subprocess.run(["ldd", str(path)], capture_output=True, text=True).stdout
        for lib in re.findall(r"NEEDED\s+(\S+)", text):
            if SYSTEM_LIBS.match(lib):
                continue
            place = re.search(rf"^\s*{re.escape(lib)} => (/\S+)", where, re.MULTILINE)
            if not OWN_LIBS.match(lib) or not place:
                sys.exit(f"error: {path.name} needs {lib}, which not every Linux has; "
                         "configure again with the bundled one (make tools)")
            if "$ORIGIN/lib" not in text:
                sys.exit(f"error: {path.name} doesn't look in lib/ for {lib}; run make tools again")
            found[lib] = Path(place[1]).resolve()
    return [(src, f"lib/{lib}") for lib, src in sorted(found.items())]


def check_glibc(paths):
    need = (0, 0)
    for path in paths:
        text = subprocess.run(["objdump", "-T", str(path)], capture_output=True, text=True).stdout
        need = max([need] + [(int(a), int(b)) for a, b in re.findall(r"GLIBC_(\d+)\.(\d+)", text)])
    print(f"needs glibc {need[0]}.{need[1]} or newer on the player's Linux")
    return f"{need[0]}.{need[1]}"


def main():
    version = (ROOT / "VERSION").read_text().strip()
    module = newest_module()
    dolphin = ROOT / "lib/ModernGekko/vendor/dolphin"
    DIST.mkdir(exist_ok=True)
    work = DIST / "work"
    shutil.rmtree(work, ignore_errors=True)
    work.mkdir()

    if WINDOWS:
        launcher = "gwgrecomp.exe"
        programs = [(BUILD / launcher, launcher), (BUILD / "gwgrecomp-game.exe", "gwgrecomp-game.exe"),
                    (module, f"g{GAME_ID}_recomp.dll")]
        programs += [(p, p.name) for p in runtime_dlls()]
        programs += [(p, p.name) for p in sorted(BUILD.glob("*.dll"))]
    else:
        launcher = "gwgrecomp"
        programs = [(BUILD / "ModernGekko", launcher), (BUILD / "moderngekko-run", "moderngekko-run"),
                    (module, f"g{GAME_ID}_recomp.so")]
    for src, _ in programs:
        if not src.is_file():
            sys.exit(f"error: {src} is missing; run the tools step first")
    if WINDOWS:
        check_dlls([src for src, _ in programs])
        needs = NEEDS_WINDOWS
    else:
        programs = [(stripped(src, work), arc) for src, arc in programs]
        libs = needed_libs([src for src, _ in programs])
        programs += libs
        needs = NEEDS_LINUX.format(glibc=check_glibc([src for src, _ in programs]))

    readme = work / "README.txt"
    readme.write_text(README.format(version=version, launcher=launcher, game_id=GAME_ID, needs=needs),
                      encoding="utf-8", newline="\r\n" if WINDOWS else "\n")
    files = programs + [(readme, "README.txt"), (ROOT / "COPYING", "COPYING"),
                        (ROOT / "icons/app.png", "icon.png")]
    files += tree(ROOT / "icons" / "steam", "steam")
    files += tree(BUILD / "Sys", "Sys")
    files += tree(ROOT / "config" / "GameSettings", "defaults/GameSettings")
    files += tree(ROOT / "config" / "Hacks", "defaults/Hacks")
    files += [(ROOT / "lib/ModernGekko/LICENSE", "licenses/ModernGekko.txt"),
              (dolphin / "COPYING", "licenses/Dolphin.txt"),
              (ROOT / "lib/lsfg/LICENSE-dxvk.txt", "licenses/dxvk.txt"),
              (ROOT / "lib/lsfg/LICENSE-lsfg-vk.md", "licenses/lsfg-vk.md")]
    files += tree(dolphin / "LICENSES", "licenses/Dolphin")

    bad = [arc for _, arc in files if FORBIDDEN.search(arc)]
    if bad:
        sys.exit("error: these must not be in a release: " + ", ".join(bad))

    name = f"gwgrecomp-v{version}-" + ("windows-x64" if WINDOWS else f"linux-{platform.machine().lower()}")
    if WINDOWS:
        out = DIST / (name + ".zip")
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
            for src, arc in files:
                z.write(src, f"{name}/{arc}")
    else:
        out = DIST / (name + ".tar.gz")
        with tarfile.open(out, "w:gz") as t:
            for src, arc in files:
                t.add(src, f"{name}/{arc}")
    shutil.rmtree(work)
    print(f"wrote {out} ({out.stat().st_size / 1e6:.0f} MB, {len(files)} files)")


if __name__ == "__main__":
    main()
