"""The contracts of the operating system's faces over the backend the program is built for: runs a runner of
tests/os/system_*_contracts.dats in a new directory, makes there what the faces cannot (symbolic links, a
directory without rights), and reads its answers.

usage: verify_system_contracts.py <system_files_contracts | system_watch_contracts>
"""
import errno
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def links_made(root):
    """The directory "links" of tests/os/files_contract.hats."""
    links = root / "links"
    (links / "dir").mkdir(parents=True)
    (links / "file").write_text("target")
    (links / "dir" / "inside").write_text("inside")
    for name, target in (("to_file", "file"), ("to_dir", "dir"), ("to_none", "none")):
        (links / name).symlink_to(target)


def keeps_attributes(root):
    probe = root / "probe"
    probe.write_text("")
    try:
        os.setxattr(probe, "user.anthracite.probe", b"1")
    except OSError as e:
        if e.errno != errno.ENOTSUP:
            raise
        return False
    finally:
        probe.unlink()
    return True


def main():
    if len(sys.argv) != 2:
        print("usage: verify_system_contracts.py <executable>", file=sys.stderr)
        return 2
    exe = os.path.abspath(sys.argv[1])
    root = Path(tempfile.mkdtemp(prefix="anthracite-os-contract-"))
    closed, shut = root / "closed", root / "shut"
    try:
        if not keeps_attributes(root):
            print(f"SKIP: {root} keeps no user attributes")
            return 77
        links_made(root)
        (shut / "tree").mkdir(parents=True)
        shut.chmod(0o311)   # may be entered, not listed
        if os.geteuid() != 0:  # nothing is closed to root
            closed.mkdir(mode=0)
        res = subprocess.run([exe, root], capture_output=True, text=True, timeout=120)
    finally:
        if closed.is_dir():
            closed.chmod(0o700)
        if shut.is_dir():
            shut.chmod(0o700)
        shutil.rmtree(root)
    print(res.stdout, end="")
    print(res.stderr, end="", file=sys.stderr)
    told = re.findall(r"^sentence=(\S+) status=(\S+)$", res.stdout, re.M)
    wrong = [name for name, status in told if status not in ("ok", "known_broken")]
    end = f"event={os.path.basename(exe)} errors=0\n"
    if res.returncode or wrong or len(told) < 30 or not res.stdout.endswith(end):
        print(f"event=system_contracts status=failed exit={res.returncode} sentences={len(told)} wrong={wrong}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
