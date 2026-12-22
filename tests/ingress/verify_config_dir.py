"""A configuration directory that cannot be made is logged, and nothing is saved.

Every case runs below one mkdtemp root, which is HOME too: the user's own configuration is never read
or written.
usage: verify_config_dir.py <config_dir_contracts>
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

NOT_SAVED = "event=config_dir status=failed reason=io_failed fallback=defaults_not_saved"
BUFS = "event=config_dir_contract buf_errors=0"


def run(exe, root, config):
    env = dict(os.environ, HOME=str(root), ANTHRACITE_CONFIG_DIR=str(config))
    res = subprocess.run([exe], capture_output=True, text=True, env=env, timeout=30)
    assert res.returncode == 0, f"exit {res.returncode}: {res.stdout}\n{res.stderr}"
    return res.stdout.splitlines()


def no_directory(exe, root):
    """A path below a regular file: no directory can be made there. The save and the read each say so."""
    blocker = root / "dosya"
    blocker.write_text("içerik")
    lines = run(exe, root, blocker / "ayar")
    assert lines == [NOT_SAVED, NOT_SAVED, "event=config_dir_contract prefs=no_directory", BUFS], lines
    assert blocker.read_text() == "içerik"
    assert sorted(p.name for p in root.iterdir()) == ["dosya"]


def made_directory(exe, root):
    """A directory that can be made is made: the vault is saved, and nothing is logged."""
    config = root / "ayar"
    lines = run(exe, root, config)
    assert lines == ["event=config_dir_contract prefs=no_file", BUFS], lines
    assert "/config-dir-contracts/vault" in (config / "vaults.json").read_text()


def main():
    if len(sys.argv) != 2:
        print("usage: verify_config_dir.py <executable>", file=sys.stderr)
        return 2
    root = Path(tempfile.mkdtemp(prefix="anthracite-config-dir-"))
    try:
        for case in (no_directory, made_directory):
            below = root / case.__name__
            below.mkdir()
            case(sys.argv[1], below)
            print(f"event=config_dir_contracts case={case.__name__} status=ok")
    finally:
        shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
