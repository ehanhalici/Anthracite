#!/usr/bin/env python3
"""Behaviour fingerprint check: run a dump harness and compare its stdout with a golden file.

The comparison is byte for byte. The test never rewrites the golden: only --update does, and
only the explicit `golden-update` build target passes it.

Digest mode (--digest-stride N) keeps large dumps small: the harness prints sections opened
by a line `section <name>` and records carrying `gid=<k>`; a record is kept verbatim when
k % N == 0, and every section ends with
`section_sha256 <name> records=<count> <sha256 of all its record lines>`, so a change in any
record (kept or not) changes the golden.

Usage: golden_check.py --golden FILE [--update] [--digest-stride N] [--timeout S] -- CMD ARGS...
Exit 0 when equal (or updated), 1 on a difference or a failed harness.
"""

import argparse
import difflib
import hashlib
import re
import subprocess
import sys

GID = re.compile(rb"\bgid=(\d+)\b")
# What a Wayland compositor does not have is told once when the window opens: nothing of what the harness does.
DISPLAY_LACKS = re.compile(rb"^event=(?:window_frame|primary_selection) status=missing .*\n", re.M)
DIFF_LINES = 120


def digest(output, stride):
    """The kept records and one SHA-256 line per section (see the module docstring)."""
    out = []
    name, count, sha = None, 0, None

    def close():
        if name is not None:
            out.append(b"section_sha256 %s records=%d %s" % (name, count, sha.hexdigest().encode()))

    for line in output.split(b"\n"):
        if line.startswith(b"section "):
            close()
            name, count, sha = line[len(b"section "):], 0, hashlib.sha256()
            out.append(line)
            continue
        m = GID.search(line)
        if name is not None and m:
            count += 1
            sha.update(line + b"\n")
            if int(m.group(1)) % stride == 0:
                out.append(line)
        elif line:
            out.append(line)
    close()
    return b"\n".join(out) + b"\n"


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--golden", required=True)
    parser.add_argument("--update", action="store_true")
    parser.add_argument("--digest-stride", type=int, default=0)
    parser.add_argument("--timeout", type=int, default=300)
    parser.add_argument("command", nargs="+")
    args = parser.parse_args(argv)
    run = subprocess.run(args.command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                         timeout=args.timeout)
    if run.returncode != 0:
        sys.stdout.write(run.stdout.decode("utf-8", "replace")[-4000:])
        sys.stdout.write(run.stderr.decode("utf-8", "replace")[-4000:])
        print(f"event=golden_check status=failed reason=harness_exit exit={run.returncode}")
        return 1
    said = DISPLAY_LACKS.sub(b"", run.stdout)
    actual = digest(said, args.digest_stride) if args.digest_stride > 0 else said
    if args.update:
        with open(args.golden, "wb") as out:
            out.write(actual)
        print(f"event=golden_check status=updated golden={args.golden} bytes={len(actual)}")
        return 0
    try:
        with open(args.golden, "rb") as handle:
            expected = handle.read()
    except FileNotFoundError:
        print(f"event=golden_check status=failed reason=no_golden golden={args.golden}")
        return 1
    if actual == expected:
        print(f"event=golden_check status=ok golden={args.golden} bytes={len(actual)}")
        return 0
    diff = list(difflib.unified_diff(
        expected.decode("utf-8", "replace").splitlines(),
        actual.decode("utf-8", "replace").splitlines(),
        "golden", "actual", lineterm="", n=1))
    print("\n".join(diff[:DIFF_LINES]))
    if len(diff) > DIFF_LINES:
        print(f"... {len(diff) - DIFF_LINES} more diff lines")
    if run.stderr:
        sys.stdout.write(run.stderr.decode("utf-8", "replace")[-2000:])
    print(f"event=golden_check status=failed reason=mismatch golden={args.golden} "
          f"expected_bytes={len(expected)} actual_bytes={len(actual)}")
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
