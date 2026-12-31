#!/usr/bin/env python3
"""Makes the files of a release out of what build.sh left: an archive for each program, the APK, and their SHA-256.

usage: pack.py <version, v0.1.1> <directory of build.sh> <new directory>
       pack.py licenses <new directory>       the texts that go into the APK (ANTHRACITE_LICENSES)
"""
import hashlib
import io
import shutil
import subprocess
import sys
import tarfile
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROGRAMS = {
    "gl-x11": "linux-opengl-x11", "gl-wayland": "linux-opengl-wayland", "cpu-x11": "linux-cpu-x11",
    "cpu-wayland": "linux-cpu-wayland", "dx-win": "windows-directx", "cpu-win": "windows-cpu",
}
LICENSES = {
    "DejaVu-Sans-Mono-LICENSE.txt": "vendor/fonts/dejavu-sans-mono/LICENSE",
    "IBM-Plex-Mono-OFL.txt": "vendor/fonts/ibm-plex-mono/OFL.txt",
    "Noto-Emoji-OFL.txt": "vendor/fonts/noto-emoji/OFL.txt",
    "Noto-Naskh-Arabic-OFL.txt": "vendor/fonts/notonaskh-arabic/OFL.txt",
    "Unicode-LICENSE.txt": "vendor/unicode/LICENSE.txt",
}
MUSL = {"musl-COPYRIGHT.txt": "tools/release/licenses/musl-COPYRIGHT.txt"}
MINGW = {"mingw-w64-COPYING.txt": "tools/release/licenses/mingw-w64-COPYING.txt"}


def contents(name, built):
    """(name in the archive, bytes, mode) of everything in the archive of that program."""
    windows = name.endswith("-win")
    program = "anthracite.exe" if windows else "anthracite"
    files = [(program, (built / name / program).read_bytes(), 0o755)]
    licenses = LICENSES | (MINGW if windows else MUSL if name.startswith("cpu-") else {})
    files += [(f"lisanslar/{n}", (ROOT / p).read_bytes(), 0o644) for n, p in sorted(licenses.items())]
    if not windows:
        files.append(("anthracite.svg", (ROOT / "icon/anthracite.svg").read_bytes(), 0o644))
        files.append(("simge_kur.sh", (ROOT / "icon/simge_kur.sh").read_bytes(), 0o755))
    return files


def pack(version, built, out):
    out.mkdir(parents=True)
    # the time of the commit: the same commit gives the same archive
    when = int(subprocess.run(["git", "-C", ROOT, "log", "-1", "--format=%ct"], check=True, capture_output=True).stdout)
    for name, public in PROGRAMS.items():
        base = f"anthracite-{version}-{public}-x86_64"
        files = contents(name, built)
        if name.endswith("-win"):
            with zipfile.ZipFile(out / f"{base}.zip", "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
                for inside, data, mode in files:
                    entry = zipfile.ZipInfo(f"{base}/{inside}", time.gmtime(when)[:6])
                    entry.compress_type = zipfile.ZIP_DEFLATED
                    entry.external_attr = mode << 16
                    archive.writestr(entry, data)
        else:
            with tarfile.open(out / f"{base}.tar.gz", "w:gz", compresslevel=9) as archive:
                for inside, data, mode in files:
                    entry = tarfile.TarInfo(f"{base}/{inside}")
                    entry.size, entry.mode, entry.mtime = len(data), mode, when
                    archive.addfile(entry, io.BytesIO(data))
    shutil.copy(built / "android" / "anthracite.apk", out / f"anthracite-{version}-android-arm64.apk")
    sums = [f"{hashlib.sha256(f.read_bytes()).hexdigest()}  {f.name}\n" for f in sorted(out.iterdir())]
    (out / "SHA256SUMS").write_text("".join(sums))


if sys.argv[1] == "licenses":
    Path(sys.argv[2]).mkdir(parents=True)
    for target, source in LICENSES.items():
        shutil.copy(ROOT / source, Path(sys.argv[2]) / target)
else:
    pack(sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]))
