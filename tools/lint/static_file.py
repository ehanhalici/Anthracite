#!/usr/bin/env python3
"""STATIC-FILE: a program of an ANTHRACITE_MUSL build is one file that needs nothing of the system it runs on.

  F001  it is not a program of this machine's kind (ELF, 64 bits, little endian)
  F002  it names a loader (PT_INTERP) or has a dynamic section (PT_DYNAMIC): some of it comes from elsewhere
  F003  it carries a version label of glibc: an object of the building machine was linked in
  F004  it holds a path of the source tree or of the build directory: it would read a file that is only here

  static_file.py --source-dir . <program>...
"""

from __future__ import annotations

import argparse
import pathlib
import re
import struct
import sys

PT_DYNAMIC, PT_INTERP = 2, 3
GLIBC = re.compile(rb"GLIBC_[0-9]")


def segments(program):
    """The kinds of the segments, None for a file that is no 64 bit little endian ELF or is cut short."""
    if len(program) < 64 or program[:6] != b"\x7fELF\x02\x01":
        return None
    offset, = struct.unpack_from("<Q", program, 32)
    size, count = struct.unpack_from("<HH", program, 54)
    if size < 56 or offset + size * count > len(program):
        return None
    return [struct.unpack_from("<I", program, offset + size * i)[0] for i in range(count)]


def check(program, source_dir):
    """What is wrong with the bytes of a program, as lines."""
    kinds = segments(program)
    if kinds is None:
        return ["F001 no 64 bit ELF program"]
    errors = [f"F002 it has {name}" for kind, name in ((PT_INTERP, "a loader"), (PT_DYNAMIC, "a dynamic section")) if kind in kinds]
    if GLIBC.search(program):
        errors.append("F003 a version label of glibc is in it")
    at = program.find(str(source_dir).encode())
    if at >= 0:
        text = re.match(rb"[ -~]*", program[at:at + 200]).group().decode()
        errors.append(f"F004 it holds {text}")
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--source-dir", type=pathlib.Path, required=True)
    parser.add_argument("programs", type=pathlib.Path, nargs="+")
    args = parser.parse_args()
    errors = [f"{path}: {error}" for path in args.programs for error in check(path.read_bytes(), args.source_dir.resolve())]
    print(*errors, sep="\n", end="\n" if errors else "")
    print(f"static_file programs={len(args.programs)} violations={len(errors)}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
