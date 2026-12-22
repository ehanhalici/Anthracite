"""Single-instance lock verification for the Anthracite executable."""
import errno
import fcntl
import os
import platform
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def run_probe(exe, args, env):
    return subprocess.run(
        [exe, *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=15,
    )


def assert_blocked(res, expected_pid):
    assert res.returncode == 1, f"expected exit 1, got {res.returncode}: {res.stdout}\n{res.stderr}"
    assert "event=single_instance status=blocked reason=already_running" in res.stdout, (
        f"missing single_instance blocked log: {res.stdout}\n{res.stderr}"
    )
    assert f"pid={expected_pid} " in res.stdout, (
        f"expected pid={expected_pid} in stdout: {res.stdout}"
    )
    assert "event=display_error" not in res.stdout and "event=display_error" not in res.stderr, (
        f"must block before opening display: {res.stdout}\n{res.stderr}"
    )


def wait_for_pid(proc, lock_path):
    """Whether proc writes its pid to the lock file, which it does once it holds the lock. The file is
    only read: a lock tried here could be held just when proc asks for it, and proc would then end as
    a second instance."""
    for _ in range(100):
        if lock_path.exists() and lock_path.read_bytes() == f"{proc.pid}\n".encode():
            return True
        if proc.poll() is not None:
            return False
        time.sleep(0.05)
    return False


def is_locked(lock_path):
    """Whether another process holds the lock; asked only of one that has it already."""
    with open(lock_path, "rb") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as exc:
            assert exc.errno in (errno.EWOULDBLOCK, errno.EAGAIN), exc
            return True
    return False


SLEEPS = ("35 ", "230 ")  # nanosleep, clock_nanosleep (x86-64)


def is_asleep(proc):
    try:
        return Path(f"/proc/{proc.pid}/syscall").read_text().startswith(SLEEPS)
    except OSError:
        return False


def late_pid_is_told(exe, env, lock_path):
    """A holder that has the lock and not yet written its pid: the file names the holder before it, and
    the new pid is written while the second instance waits. Whether that wait was seen in time."""
    fd = os.open(str(lock_path), os.O_CREAT | os.O_RDWR, 0o644)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        os.ftruncate(fd, 0)
        os.pwrite(fd, b"111111\n", 0)
        proc = subprocess.Popen([exe], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
        seen = False
        while not seen and proc.poll() is None:
            seen = is_asleep(proc)
        os.pwrite(fd, b"424242\n", 0)
        out, err = proc.communicate(timeout=15)
    finally:
        os.close(fd)
    if seen:
        assert_blocked(subprocess.CompletedProcess([exe], proc.returncode, out, err), 424242)
    return seen


def main():
    if len(sys.argv) != 2:
        print("usage: verify_single_instance.py <executable>", file=sys.stderr)
        return 2
    exe = sys.argv[1]

    with tempfile.TemporaryDirectory(prefix="anth-single-inst-") as tmp:
        cfg = Path(tmp) / "cfg"
        cfg.mkdir()
        lock_path = cfg / "instance.lock"

        headless_env = dict(os.environ, DISPLAY="", ANTHRACITE_CONFIG_DIR=str(cfg))

        # 1. Held flock blocks both normal launch and selftest sharing ANTHRACITE_CONFIG_DIR.
        fd = os.open(str(lock_path), os.O_CREAT | os.O_RDWR, 0o644)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            os.ftruncate(fd, 0)
            os.pwrite(fd, b"424242\n", 0)

            res_app = run_probe(exe, [], headless_env)
            assert_blocked(res_app, 424242)

            res_st = run_probe(exe, ["--selftest"], headless_env)
            assert_blocked(res_st, 424242)
        finally:
            fcntl.flock(fd, fcntl.LOCK_UN)
            os.close(fd)

        # The pid of a holder that writes it a moment after it took the lock. The wait is 50 ms long: a
        # busy machine may let it pass unseen, so it is looked for again.
        if platform.machine() == "x86_64":
            assert any(late_pid_is_told(exe, headless_env, lock_path) for _ in range(10)), (
                "the second instance never waited for the holder's pid"
            )

        # 2. Stale instance.lock file after unlock/crash must not block next launch.
        assert lock_path.exists()
        res_after = run_probe(exe, [], headless_env)
        assert res_after.returncode == 1
        assert "event=display_error status=failed error=cannot_open_display" in res_after.stdout, (
            f"expected lock acquisition to proceed to display check: {res_after.stdout}\n{res_after.stderr}"
        )

        # 3. Without a lock the session still starts, and says why it has none: no configuration
        # directory can be made below a regular file, and a directory cannot be opened as a lock file.
        blocker = Path(tmp) / "dosya"
        blocker.write_text("")
        taken = Path(tmp) / "taken"
        (taken / "instance.lock").mkdir(parents=True)
        for config in (blocker / "cfg", taken):
            res_free = run_probe(exe, [], dict(headless_env, HOME=tmp, ANTHRACITE_CONFIG_DIR=str(config)))
            assert res_free.returncode == 1
            lines = res_free.stdout.splitlines()
            unlocked = "event=single_instance status=unavailable reason=io_failed fallback=run_without_lock"
            assert lines.count(unlocked) == 1, f"missing unavailable log: {res_free.stdout}\n{res_free.stderr}"
            assert "event=display_error status=failed error=cannot_open_display" in lines[lines.index(unlocked):], (
                f"expected the session to go on without the lock: {res_free.stdout}\n{res_free.stderr}"
            )

        # 4. Live dual-process GUI test when an X display is present.
        if os.environ.get("DISPLAY"):
            vault = Path(tmp) / "vault"
            vault.mkdir()
            live_env = dict(os.environ, ANTHRACITE_CONFIG_DIR=str(cfg))
            proc = subprocess.Popen(
                [exe, str(vault)],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                env=live_env,
            )
            try:
                assert wait_for_pid(proc, lock_path), "first instance failed to acquire instance.lock in time"
                assert is_locked(lock_path), "the first instance published its pid without the lock"

                res_dup = run_probe(exe, [str(vault)], live_env)
                assert_blocked(res_dup, proc.pid)
            finally:
                proc.kill()
                proc.wait(timeout=10)

            # Confirm kernel releases lock immediately even after SIGKILL.
            pfd = os.open(str(lock_path), os.O_RDWR)
            try:
                fcntl.flock(pfd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                fcntl.flock(pfd, fcntl.LOCK_UN)
            finally:
                os.close(pfd)

    print("event=single_instance_contracts status=passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
