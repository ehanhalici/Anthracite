#!/usr/bin/env python3
"""The backend of Windows (src/os_win) as its programs see it, in new directories of its own.

usage: verify_win_system.py <files | watch | system> <executable> [prefix...]

prefix: what the program is started with (wine). No link that a program would be started for is opened here."""
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path



def fnv(data):
    h = 14695981039346656037
    for byte in data:
        h = (h ^ byte) * 1099511628211 % 2**64
    return "%016x" % h


class Runner:
    def __init__(self, exe, prefix):
        self.exe, self.prefix = os.path.abspath(exe), prefix
        self.environment = dict(os.environ, DISPLAY="", WAYLAND_DISPLAY="")

    def path(self, path):
        """The path as the program is told it: Wine has the root of this system as the drive Z:."""
        return ("Z:" if self.prefix else "") + str(path).replace("\\", "/")

    def start(self, *words, cwd=None, env=None):
        return subprocess.Popen([*self.prefix, self.exe, *words], stdout=subprocess.PIPE, stderr=subprocess.PIPE, cwd=cwd,
                                env={**self.environment, **(env or {})})

    def run(self, *words, cwd=None, env=None, timeout=300):
        process = self.start(*words, cwd=cwd, env=env)
        try:
            out, err = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            process.kill()
            process.communicate()
            raise
        return process.returncode, out, err

    def lines(self, *words, **how):
        code, out, err = self.run(*words, **how)
        assert code == 0, (words, code, out[-500:], err[-500:])
        return out.decode().replace("\r\n", "\n").splitlines()


def sentences(runner, root, least):
    """Runs a contract in root and reads its answers."""
    code, out, err = runner.run(runner.path(root), "wine" if runner.prefix else "windows", cwd=root)
    text = out.decode(errors="replace").replace("\r\n", "\n")
    print(text, end="")
    print(err.decode(errors="replace"), end="", file=sys.stderr)
    told = re.findall(r"^sentence=(\S+) status=(\S+)$", text, re.M)
    wrong = [name for name, status in told if status not in ("ok", "known_broken", "not_asked")]
    end = f"event={Path(runner.exe).stem} errors=0\n"
    if code or wrong or len(told) < least or not text.endswith(end):
        print(f"event=win_system status=failed exit={code} sentences={len(told)} wrong={wrong}")
        return 1
    return 0


def linked(runner, kind, link, target):
    """A link as the shell of Windows makes one: a junction (/J), a symbolic link of a folder (/D) or of a file ("")."""
    named = [("Z:" if runner.prefix and p.is_absolute() else "") + str(p).replace("/", "\\") for p in (link, Path(target))]
    shell = subprocess.run([*runner.prefix, "cmd", "/c", "mklink", *([kind] if kind else []), *named], env=runner.environment,
                           capture_output=True, timeout=60)
    assert shell.returncode == 0, (kind, link, shell.stdout[-300:], shell.stderr[-300:])


def files(runner, root):
    # the directory "links" of tests/os/files_contract.hats
    links = root / "links"
    (links / "dir").mkdir(parents=True)
    (links / "file").write_text("target")
    (links / "dir" / "inside").write_text("inside")
    linked(runner, "", links / "to_file", "file")
    linked(runner, "/D", links / "to_dir", "dir")
    linked(runner, "", links / "to_none", "none")
    closed = root / "closed"
    if os.name != "nt" and os.geteuid() != 0:
        closed.mkdir(mode=0)
    (root / "read_only").mkdir()
    (root / "read_only" / "note").write_text("kept")
    (root / "read_only" / "other").write_text("other")
    (root / "read_only" / "note").chmod(0o444)
    (root / "broken_off").mkdir()
    (root / "broken_off" / "note").write_text("before")
    (root / "broken_off" / f".anthracite-new-{fnv(b'note')}-000-note.tmp").write_text("half of a text that is longer than the next one")
    (root / "outside").mkdir()
    (root / "outside" / "kept").write_text("kept")
    (root / "tree" / "d").mkdir(parents=True)
    (root / "tree" / "d" / "file").write_text("x")
    linked(runner, "/J", root / "tree" / "d" / "to_outside", root / "outside")
    linked(runner, "/D", root / "tree" / "d" / "to_outside_too", "../../outside")
    try:
        return sentences(runner, root, 60)
    finally:
        if closed.is_dir():
            closed.chmod(0o700)
        (root / "read_only" / "note").chmod(0o644)


def watch(runner, root):
    return sentences(runner, root, 30)


# ---- The rest ----

def seen(path, seconds=60):
    end = time.monotonic() + seconds
    while not path.exists():
        assert time.monotonic() < end, path
        time.sleep(0.005)


def words(runner, root):
    """The words a program is started with are those it is told, but that a path has '/' between its parts."""
    for given in ([], ["a", "b c", ""], ["Günlük İğdır.md", "ملاحظات", "📝"], ['a"b', 'c\\"d', "e\\\\", 'f\\\\"', "\\"], ["C:\\kasa\\not.md", "-v\\x"],
                  ["k" * 20000], ["w%d" % i for i in range(61)]):
        told = runner.lines("words", *given)[1:]
        wanted = ["words", *(w if w.startswith("-") else w.replace("\\", "/") for w in given)]
        assert told == ["word=" + w.encode().hex() for w in wanted], (given, told)


def variables(runner, root):
    env = {"ANTHRACITE_TEST_A": "bir iki", "ANTHRACITE_TEST_B": "Günlük 📝\\x", "ANTHRACITE_CONFIG_DIR": "C:\\ayar\\ş", "ANTHRACITE_EMOJI_FONT": "C:\\yazı\\e.ttf", "ANTHRACITE_TEST_C": "v" * 30000}
    names = [*env, "ANTHRACITE_TEST_NONE", "ANTHRACITE_TEST_A"]
    wanted = [("value=" + (v.replace("\\", "/") if n.endswith(("CONFIG_DIR", "_FONT")) else v).encode().hex()) for n, v in env.items()]
    wanted += ["none", wanted[0]]
    assert runner.lines("variables", *names, env=env) == wanted * 2
    known = runner.lines("variables", "APPDATA", "LOCALAPPDATA", "USERPROFILE", "WINDIR")
    for line in known:
        path = bytes.fromhex(line.removeprefix("value=")).decode()
        assert re.match(r"[A-Za-z]:/", path) and "\\" not in path, path


def lock(runner, root):
    """One process has the lock; the file names it meanwhile; it is free when that one ends, however it does."""
    path = root / "instance.lock"
    path.write_text("999999 an old line that is longer\n")

    def ask(number):
        return runner.start("lock", runner.path(path), runner.path(root / f"told{number}"), runner.path(root / "go"))

    def answers(process):
        out, err = process.communicate(timeout=60)
        assert process.returncode == 0, (process.returncode, err[-300:])
        return out.decode().replace("\r\n", "\n").splitlines()

    first = ask(1)
    seen(root / "told1")
    second = ask(2)
    seen(root / "told2")
    named = path.read_text()
    # ended by the system in the middle of it
    third = ask(3)
    seen(root / "told3")
    (root / "go").touch()
    a, b, c = answers(first), answers(second), answers(third)
    pid = re.fullmatch(r"lock=taken pid=(\d+)", a[0])[1]
    assert a[1] == f"lock=busy pid={pid}" and named == pid + "\n", (a, named)
    assert b[:2] == [f"lock=busy pid={pid}"] * 2 and c[:2] == b[:2], (b, c)

    # two at once, again and again: one of them has it
    for turn in range(10):
        (root / "go").unlink()
        for number in (1, 2):
            (root / f"told{number}").unlink()
        both = [ask(1), ask(2)]
        seen(root / "told1")
        seen(root / "told2")
        (root / "go").touch()
        told = [answers(p)[0].split(" ")[0] for p in both]
        assert sorted(told) == ["lock=busy", "lock=taken"], (turn, told)

    (root / "go").unlink()
    (root / "told1").unlink()
    killed = ask(1)
    seen(root / "told1")
    held = int(path.read_text())
    if runner.prefix:
        subprocess.run([*runner.prefix, "taskkill", "/F", "/PID", str(held)], env=runner.environment, capture_output=True, timeout=60)
    else:
        killed.kill()
    killed.communicate(timeout=60)
    (root / "go").touch()
    after = answers(ask(4))
    assert after[0].startswith("lock=taken"), after

    none = answers(runner.start("lock", runner.path(root / "none" / "lock"), runner.path(root / "told5"), runner.path(root / "go")))
    assert none == ["lock=none"] * 3, none


def stop(runner, root):
    """Ctrl+C is noted and ends nothing: the program does that itself. Wine gives SIGINT to a program as one."""
    process = runner.start("stop", runner.path(root / "listens"))
    seen(root / "listens")
    process.send_signal(signal.SIGINT)
    out, _ = process.communicate(timeout=60)
    told = out.decode().replace("\r\n", "\n").splitlines()
    assert told == ["before wake=true came=false", "after wake=false came=false", "stop came=true"], (process.returncode, told)
    assert process.returncode == 0


def temp(runner, root):
    """The directory of a self test goes with the process, and stays when it is asked to."""
    def asked(env):
        told = runner.lines("temp", env=env)
        path = bytes.fromhex(told[0].removeprefix("temp=")).decode()
        assert "/anthracite-selftest-" in path and told[1:] == ["made=true", "value=" + path.encode().hex()], told
        return path

    def is_there(path):
        if runner.prefix:
            shell = subprocess.run([*runner.prefix, "cmd", "/c", "if", "exist", path.replace("/", "\\") + "\\sub\\note", "echo", "there"],
                                   env=runner.environment, capture_output=True, timeout=60)
            return b"there" in shell.stdout
        return os.path.exists(path + "/sub/note")

    assert not is_there(asked({}))
    kept = asked({"ANTHRACITE_KEEP_SELFTEST_DIR": "1"})
    assert is_there(kept), kept


def links(runner, root):
    """Nothing but a page or an address leaves the program; each of the others is told in the log."""
    refused = ["file:///C:/Windows/System32/calc.exe", "C:/Windows/System32/calc.exe", "//server/share/a.exe", "not.md", "javascript:x", "ms-settings:x", "http:", "http:x"]
    code, out, err = runner.run("links", *refused)
    told = err.decode().replace("\r\n", "\n")
    assert code == 0 and out == b"" and told.count("link_refused") == len(refused), (code, out, told)


def fonts(runner, root):
    told = runner.lines("fonts")
    for line in told[:2]:
        name, has, path = re.fullmatch(r"(\w+)=(\w+) ([0-9a-f]*)", line).groups()
        path = bytes.fromhex(path).decode()
        assert (path == "") == (has == "false"), line
        print(f"event=win_system font={name} path={path or 'none'}")
    assert told[2] == "small=false ", told


def machine(runner, root):
    told = runner.lines("machine")
    print("event=win_system " + " ".join(told))
    text = " ".join(told)
    number = {k: int(v) for k, v in re.findall(r"(\w+)=(\d+)", text)}
    assert 0 <= number["cores"] <= 32 and 4096 <= number["share"] <= 1 << 30, told
    assert 20_000_000 <= number["pause20ms_ns"] < 200_000_000 and number["pause200us_ns"] >= 200_000, told
    assert 500 < number["kib"] < 1 << 20 and 20_000_000 <= number["thread_ns"] <= 200_000_000 and number["of_none"] == 0, told
    assert runner.lines("system_words") == ["settings=APPDATA folder=[] path=C:/a/b/c"]


def lines(runner, root):
    """The line of the program ends as the C library of Windows ends one; the line of the log is one write of its own."""
    code, out, err = runner.run("lines", "ş📝")
    print(f"event=win_system stdout={out!r} stderr={err!r}")
    assert code == 0 and out == "ş line of the program\r\n".encode(), out
    assert re.fullmatch(r"\[WARN\] \[[^\]]+\] \[test\] event=x: ş📝\n", err.decode()), err


def system(runner, root):
    for case in (words, variables, lock, stop, temp, links, fonts, machine, lines):
        place = root / case.__name__
        place.mkdir()
        case(runner, place)
        print(f"event=win_system case={case.__name__} status=ok", flush=True)
    return 0


def main():
    if len(sys.argv) < 3:
        print(__doc__, file=sys.stderr)
        return 2
    runner = Runner(sys.argv[2], sys.argv[3:])
    root = Path(tempfile.mkdtemp(prefix="anthracite-win-"))
    try:
        return {"files": files, "watch": watch, "system": system}[sys.argv[1]](runner, root)
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
