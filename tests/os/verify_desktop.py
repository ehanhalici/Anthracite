"""The programs of the desktop: what fc-list and fc-match print becomes the file of a font, and an address
reaches xdg-open as one word. Every program is a stand-in in a PATH of its own: no browser opens.

usage: verify_desktop.py <desktop_contracts>
"""
import json
import os
import shlex
import subprocess
import sys
import tempfile
import time
from pathlib import Path

MONO = ["DejaVu Sans Mono:style=Book", "Ubuntu Mono:style=Regular", ":mono"]
ARABIC = [":lang=ar", "-f", "%{file}"]
ROOM = 512

BROWSER = """#!{python} -I
import json, os, sys, time
from pathlib import Path
at = Path({at!r})
streams = [os.readlink(f"/proc/self/fd/{{fd}}") for fd in range(3)]
others = sorted(int(fd) for fd in os.listdir("/proc/self/fd") if int(fd) > 2 and os.path.exists(f"/proc/self/fd/{{fd}}"))
print("noise")
print("noise", file=sys.stderr)
(at / "part").write_text(json.dumps([sys.argv[1:], streams, others]))
(at / "part").rename(at / "opened")
while not (at / "go").exists():
    time.sleep(0.01)
(at / "ended").touch()
"""


def script(path, text):
    path.write_text(text)
    path.chmod(0o755)


def octal(data):
    return "".join("\\%03o" % byte for byte in data)


def stand_in(at, name, answers):
    """A program that notes its words and prints the answer for its first word: (bytes, exit code)."""
    arms = "".join(f"{shlex.quote(word)}) printf '{octal(out)}'; exit {code};;\n" for word, (out, code) in answers.items())
    note = shlex.quote(str(at / "asked"))
    script(at / name, f"#!/bin/sh\necho noise >&2\nprintf '%s\\n' \"$@\" >> {note}\ncase \"$1\" in\n{arms}esac\n")


def run(exe, at, *words):
    res = subprocess.run([exe, *words], env={"PATH": str(at)}, capture_output=True, timeout=30)
    assert (res.returncode, res.stderr) == (0, b""), res
    return res.stdout


def asked(at):
    note = at / "asked"
    words = note.read_text().splitlines() if note.exists() else []
    note.unlink(missing_ok=True)
    return words


def cut(line, size):
    """What a line of fc-list names, read into size bytes."""
    kept = line[:line.find(b"\n") + 1 or None][:size - 1]
    return min((kept.split(end)[0] for end in (b":", b"\n", b"\0")), key=len)


def mono_font(exe, at):
    font = b"/fonts/a.ttf: \n"
    empty = (b"", 0)
    cases = [
        [(font, 0)], [(font + b"/fonts/b.ttf: \n", 0)], [empty, (font, 0)], [empty, empty, (font, 0)], [empty] * 3,
        [(font, 1)], [(b":\n", 0), (font, 0)], [(b"\n" + font, 0), (b"/fonts/b.ttf\n", 0)], [(b"\0/x: \n", 0), empty, (font, 0)],
        [(b":\n", 0), (b"\n", 0), (b"\0", 0)], [(b"/fonts/a b.ttf", 0)], [("/yazı/şğü.ttf: x\n".encode(), 0)], [(b"/a\0b:\n", 0)],
        [(b"/a\n:b", 0)], [(b"/a::b:\n", 0)], [(b"/" + b"k" * 508 + b": \n", 0)], [(b"/" + b"k" * 509 + b": \n", 0)],
        [(b"/" + b"k" * 510 + b": \n", 0)], [(b"/" + b"k" * 511 + b": \n", 0)], [(b"/" + b"k" * 9000 + b": \n", 0)],
        [(font * 20000, 0)],
    ]
    for case in cases:
        answers = dict(zip(MONO, case))
        stand_in(at, "fc-list", answers)
        for size in (ROOM, ROOM - 1, 14, 13, 12, 3, 2):
            names = [cut(answers.get(word, empty)[0], size) for word in MONO]
            hit = next((i for i, name in enumerate(names) if name), None)
            want = b"found=false file=[]\n" if hit is None else b"found=true file=[%s]\n" % names[hit]
            got = run(exe, at, "mono", str(size))
            assert got == want, (size, [out[:40] for out, _ in case], got, want)
            tried = MONO[:hit + 1] if hit is not None else MONO
            assert asked(at) == [word for pattern in tried for word in (pattern, "file")]
    for size in (0, 1):
        assert run(exe, at, "mono", str(size)) == b"found=false file=[]\n"
        assert asked(at) == []
    (at / "fc-list").unlink()
    assert run(exe, at, "mono", "511") == b"found=false file=[]\n"


def arabic_font(exe, at):
    font = at / "yazı tipi:a.ttf"
    font.touch()
    there, gone = os.fsencode(font), os.fsencode(at / "gone.ttf")
    long = b"/" + b"k" * 600
    cases = [
        (there, 0, True, there), (there, 1, False, b""), (gone, 0, False, gone), (gone, 3, False, b""), (b"", 0, False, b""),
        (b"", 1, False, b""), (there + b"\n", 0, False, there + b"\n"), (there + b"\0x", 0, True, there), (b"\0", 0, False, b""),
        (b"\n", 0, False, b"\n"), (long, 0, False, long[:ROOM - 1]), (b"k" * 200000, 0, False, b""),
    ]
    for out, code, found, name in cases:
        stand_in(at, "fc-match", {ARABIC[0]: (out, code)})
        want = b"found=%s file=[%s]\n" % (b"true" if found else b"false", name)
        got = run(exe, at, "arabic", str(ROOM))
        assert got == want, (out[:40], code, got, want)
        assert asked(at) == ARABIC
    for size in (0, 1):
        assert run(exe, at, "arabic", str(size)) == b"found=false file=[]\n"
        assert asked(at) == []
    (at / "fc-match").unlink()
    assert run(exe, at, "arabic", str(ROOM)) == b"found=false file=[]\n"


def wait_for(path):
    for _ in range(1000):
        if path.exists():
            return
        time.sleep(0.01)
    raise AssertionError(f"{path.name} did not come")


def links(exe, at):
    """The address is one word whatever is in it; the caller does not wait for the browser, whose streams
    lead nowhere."""
    addresses = ["https://example.org/a?b=c&d=e#f", "x; touch pwned", "$(touch pwned)`touch pwned`", "a b\n'\"\\*", "--help", "şğü", " "]
    for address in addresses:
        script(at / "xdg-open", BROWSER.format(python=sys.executable, at=str(at)))
        assert run(exe, at, "open", address) == b"asked\n"
        wait_for(at / "opened")
        words, streams, others = json.loads((at / "opened").read_text())
        assert (words, streams, others) == ([address], ["/dev/null"] * 3, []), (words, streams, others)
        assert not (at / "ended").exists()
        (at / "go").touch()
        wait_for(at / "ended")
        for name in ("opened", "go", "ended"):
            (at / name).unlink()
        assert not list(at.rglob("pwned")) and not Path("pwned").exists()
    assert run(exe, at, "open", "") == b"asked\n"
    time.sleep(0.3)
    assert not (at / "opened").exists()
    (at / "xdg-open").unlink()
    assert run(exe, at, "open", addresses[0]) == b"asked\n"


def main():
    if len(sys.argv) != 2:
        print("usage: verify_desktop.py <executable>", file=sys.stderr)
        return 2
    exe = os.path.abspath(sys.argv[1])
    for case in (mono_font, arabic_font, links):
        with tempfile.TemporaryDirectory(prefix="anthracite-desktop-") as at:
            case(exe, Path(at))
        print(f"event=desktop_contracts case={case.__name__} status=ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
