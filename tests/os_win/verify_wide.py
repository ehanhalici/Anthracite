#!/usr/bin/env python3
"""verify_wide.py WIDE_CONTRACTS [PREFIX...]: every character of Unicode, as Python says it in UTF-8 and UTF-16.

PREFIX: what the program is started with (wine)."""
import pathlib
import subprocess
import sys
import tempfile


def main():
    program, prefix = sys.argv[1], sys.argv[2:]
    text = "".join(chr(c) for c in range(1, 0x110000) if not 0xD800 <= c <= 0xDFFF)
    with tempfile.TemporaryDirectory(prefix="anthracite-wide-") as work:
        said = pathlib.Path(work, "utf8"), pathlib.Path(work, "utf16")
        said[0].write_bytes(text.encode("utf-8"))
        said[1].write_bytes(text.encode("utf-16-le"))
        return subprocess.run([*prefix, program, *map(str, said)], timeout=60).returncode


if __name__ == "__main__":
    sys.exit(main())
