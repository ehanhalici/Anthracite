#!/usr/bin/env python3
"""The window of Windows (src/win_win32, src/surf_cpu_win32) as another program meets it: what it shows, pixel by pixel,
and what it tells of what is typed, pointed at, copied and asked of it. Wine runs the program, so the other side is an X
server: xdotool types and points, xclip copies.

usage: verify_w32_window.py <w32_window_contracts> <wine>

77 when there is no display, no Wine, or no xdotool, and on the display :0: the keys, the pointer and the keyboard map
there are the user's. Without xclip the clipboard is held against this program alone.
"""
import ctypes
import os
import pathlib
import select
import shutil
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "surf_cpu_x11"))
from verify_cpu_window import HIGH, WIDE, Screen, colors, painted  # noqa: E402

WM_CLOSE, WM_QUERYENDSESSION, WM_ENDSESSION = 0x10, 0x11, 0x16
WM_KEYDOWN, WM_CHAR, WM_DEADCHAR, WM_SYSCOMMAND, WM_MOUSEWHEEL = 0x100, 0x102, 0x103, 0x112, 0x20A
SC_SIZE_CORNER, SC_MINIMIZE, SC_RESTORE = 0xF008, 0xF020, 0xF120
SHIFT, CTRL, ALT, ALTGR = 50, 37, 64, 108       # key codes of the X server
LEFT, RIGHT, BACK, ENTER, TAB, ESCAPE, F1 = 257, 258, 261, 265, 266, 267, 272
FRAME = [(10, 10, 100, 50, 0xFF0000), (0, 700, WIDE, 20, 0x00FF00), (300, 200, 400, 300, 0x3366CC)]


def run(*command, **more):
    return subprocess.run([str(c) for c in command], capture_output=True, timeout=60, **more)


class Runner:
    """The program with the window; a step answers the lines it tells."""

    def __init__(self, wine, exe, log):
        self.process = subprocess.Popen([wine, exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=log, text=True)
        self.first = self.line()

    def line(self):
        got = self.process.stdout.readline()
        assert got, f"the program ended: {self.process.wait()}"
        return got.rstrip()

    def ask(self, *numbers):
        self.process.stdin.write(" ".join(map(str, numbers)) + "\n")
        self.process.stdin.flush()

    def told(self):
        lines = []
        while not (line := self.line()).startswith("done"):
            lines.append(line)
        self.running = line == "done running=1"
        return lines

    def step(self, *numbers):
        self.ask(*numbers)
        return self.told()

    def events(self, ms=300, kinds=None):
        found = [dict(word.split("=", 1) for word in line.split()) for line in self.step(2, ms)]
        return [e for e in found if kinds is None or e["event"] in kinds]

    def end(self):
        self.ask(3, 0)
        rest = self.process.stdout.read().split()
        return rest, self.process.wait(30)


def text_of(event):
    return bytes(int(b) for b in event["text"].split(".")[:-1]).decode()


def key_of(event):
    return event["mods"], int(event["key"]), int(event["letter"]), text_of(event)


class Test:
    def __init__(self, exe, wine, screen, log):
        self.exe, self.wine, self.screen, self.log, self.done = exe, wine, screen, log, 0
        self.open()

    def open(self):
        self.runner = Runner(self.wine, self.exe, self.log)
        assert self.runner.first == f"window=open w={WIDE} h={HIGH}", self.runner.first
        for _ in range(100):
            found = run("xdotool", "search", "--name", "^Anthracite$").stdout.split()
            if found:
                break
            time.sleep(0.1)
        assert found, "the window is not on the display"
        self.window = int(found[-1])
        assert ("resize", str(WIDE), str(HIGH)) in [(e["event"], e["x"], e["y"]) for e in self.runner.events()]
        run("xdotool", "windowfocus", "--sync", self.window)
        self.runner.events()

    def same(self, what, got, wanted):
        assert got == wanted, f"{what}: {got!r}, not {wanted!r}"
        self.done += 1

    # ---- What it shows ----

    def shows(self, what, rects, w, h):
        self.runner.step(2, 100)        # Wine hands on what was drawn when the program waits
        time.sleep(0.2)
        got = self.screen.read(self.window, w, h)
        wrong = [sum(a != b for a, b in zip(x, y)) for x, y in zip(got, painted(rects, w, h))]
        self.same(what, wrong, [0, 0, 0])

    def draw(self, rects):
        numbers = [n for r in rects for n in r]
        return self.runner.step(1, len(rects), *numbers)

    def frames(self):
        self.draw(FRAME)
        self.shows("the first frame", FRAME, WIDE, HIGH)
        changed = FRAME[:2] + [(300, 220, 400, 300, 0xCC6633)]
        self.draw(changed)
        self.shows("a frame that changed in the middle", changed, WIDE, HIGH)
        over = self.screen.cover(0, 0, 500, 400)
        self.runner.events()
        self.screen.uncover(over)
        self.shows("what lay under another window", changed, WIDE, HIGH)

    def sizes(self):
        self.runner.step(15, 900, 700)
        size = self.runner.events(kinds=("resize",))[-1]
        w, h = int(size["x"]), int(size["y"])
        self.draw(FRAME)
        self.shows("a frame of another size", FRAME, w, h)
        self.runner.step(15, 100, 100)
        least = self.runner.events(kinds=("resize",))[-1]
        self.same("the least size", (least["x"], least["y"]), ("640", "400"))
        self.runner.step(17, 1000, 800)
        moved = self.runner.events(kinds=("resize",))[-1]
        self.same("the place on another screen", int(moved["x"]) > 900 and int(moved["y"]) > 700, True)
        self.runner.step(13, WM_SYSCOMMAND, SC_MINIMIZE, 0)
        self.same("a window that is hidden has no size", self.runner.events(kinds=("resize",)), [])
        self.runner.step(13, WM_SYSCOMMAND, SC_RESTORE, 0)
        shown = self.runner.events(kinds=("resize",))
        self.same("nor another one after it", {(e["x"], e["y"]) for e in shown} <= {(moved["x"], moved["y"])}, True)

    def dragged_edge(self):
        """The user holds the edge: Windows runs the messages itself and the program draws nothing."""
        self.runner.step(15, 800, 600)
        size = self.runner.events(kinds=("resize",))[-1]
        w, h = int(size["x"]), int(size["y"])
        self.draw([(0, 0, w // 2, h, 0xFF0000), (w // 2, 0, w, h, 0x0000FF)])
        self.runner.events()
        x, y = self.screen.place(self.window)
        run("xdotool", "mousemove", x + w - 2, y + h - 2)
        run("xdotool", "mousedown", 1)
        self.runner.events()
        self.runner.step(13, WM_SYSCOMMAND, SC_SIZE_CORNER, 0)
        self.runner.ask(2, 0)
        time.sleep(0.5)
        for part in range(1, 6):
            run("xdotool", "mousemove", x + w - 2 + 20 * part, y + h - 2 + 10 * part)
            time.sleep(0.1)
        time.sleep(0.5)
        assert self.process_waits(), "the program had the messages while the edge was held"
        wide, high = self.extent()
        assert wide > w and high > h, f"the window did not follow the edge: {wide}x{high}, was {w}x{h}"
        blue, _, red = self.screen.read(self.window, wide, high)
        row = (high - 5) * wide
        self.same("the last frame, stretched, up to the new edge",
                  (red[row + 5], blue[row + 5], red[row + wide - 5], blue[row + wide - 5]), (255, 0, 0, 255))
        run("xdotool", "mouseup", 1)
        self.runner.told()
        self.runner.events()

    def process_waits(self):
        """The step asked last has not told anything: Windows has not come back from the edge."""
        return not select.select([self.runner.process.stdout], [], [], 0)[0]

    def extent(self):
        said = run("xdotool", "getwindowgeometry", "--shell", self.window).stdout.decode()
        size = dict(line.split("=") for line in said.split())
        return int(size["WIDTH"]), int(size["HEIGHT"])

    # ---- Keys ----

    def press(self, code, *held):
        down = [part for k in held for part in ("keydown", k)]
        up = [part for k in reversed(held) for part in ("keyup", k)]
        run("xdotool", *down, "key", code, *up)
        found = [key_of(e) for e in self.runner.events(kinds=("key",))]
        return found[len(held):]

    def keys(self, layout, cases):
        run("setxkbmap", *layout, check=True)
        time.sleep(0.5)
        self.runner.events()
        for what, code, held, wanted in cases:
            self.same(f"{' '.join(layout)}: {what}", self.press(code, *held), wanted)

    def layouts(self):
        self.keys(("us",), [
            ("a", 38, (), [("000", 97, 97, "a")]),
            ("shift a", 38, (SHIFT,), [("010", 97, 97, "A")]),
            ("ctrl c", 54, (CTRL,), [("100", 99, 99, "")]),
            ("ctrl shift z", 52, (CTRL, SHIFT), [("110", 122, 122, "")]),
            ("alt x", 53, (ALT,), [("001", 120, 120, "x")]),
            ("alt alone", ALT, (), [("000", 0, 0, "")]),
            ("a after it", 38, (), [("000", 97, 97, "a")]),
            ("return", 36, (), [("000", ENTER, 0, "\r")]),
            ("ctrl return", 36, (CTRL,), [("100", ENTER, 0, "\r")]),
            ("ctrl space", 65, (CTRL,), [("100", 32, 0, "")]),
            ("backspace", 22, (), [("000", BACK, 0, "\b")]),
            ("shift tab", 23, (SHIFT,), [("010", TAB, 0, "\t")]),
            ("escape", "Escape", (), [("000", ESCAPE, 0, "\x1b")]),
            ("ctrl left", 113, (CTRL,), [("100", LEFT, 0, "")]),
            ("F10", 76, (), [("000", F1 + 9, 0, "")]),
            ("a after F10", 38, (), [("000", 97, 97, "a")]),
        ])
        self.keys(("tr",), [
            ("dotless i", 31, (), [("000", 0, 0, "ı")]),
            ("i", 48, (), [("000", 105, 105, "i")]),
            ("capital dotted i", 48, (SHIFT,), [("010", 0, 0, "İ")]),
            ("capital dotless i", 31, (SHIFT,), [("010", 105, 105, "I")]),
            ("s with cedilla", 47, (), [("000", 0, 0, "ş")]),
            ("altgr q is no shortcut", 24, (ALTGR,), [("000", 64, 0, "@")]),
            ("altgr e", 26, (ALTGR,), [("000", 0, 0, "€")]),
            ("ctrl c", 54, (CTRL,), [("100", 99, 99, "")]),
            ("ctrl i", 48, (CTRL,), [("100", 105, 105, "")]),
        ])
        self.keys(("tr", "-variant", "f"), [
            ("the key of s types i", 39, (), [("000", 105, 105, "i")]),
            ("ctrl with the letter of the layout", 54, (CTRL,), [("100", 118, 118, "")]),
        ])
        self.keys(("us,ara",), [("ctrl c, Latin group", 54, (CTRL,), [("100", 99, 99, "")])])
        self.keys(("ara",), [
            ("sheen", 38, (), [("000", 0, 0, "ش")]),
            ("lam alef", 56, (), [("000", 0, 0, "ل"), ("000", 0, 0, "ا")]),
            ("shift", 48, (SHIFT,), [("010", 34, 0, '"')]),
        ])
        # Wine gives the keys of an Arabic layout other virtual keys than Windows does, so this one is told by itself.
        run("xdotool", "keydown", CTRL)
        self.runner.events()
        self.same("ara: ctrl with the key C", self.post((WM_KEYDOWN, ord("C"), 1)), [("100", 99, 99, "")])
        run("xdotool", "keyup", CTRL)
        self.keys(("us",), [])
        run("xdotool", "keydown", 38)
        time.sleep(1.2)
        run("xdotool", "keyup", 38)
        held = [key_of(e) for e in self.runner.events(kinds=("key",))]
        assert len(held) > 3 and set(held) == {("000", 97, 97, "a")}, f"a key held down: {held}"

    def post(self, *messages):
        for message in messages:
            self.runner.step(13, *message)
        return [key_of(e) for e in self.runner.events(kinds=("key",))]

    def posted_keys(self):
        """What Wine does not send by itself: these messages are those Windows documents."""
        other = 0xDF        # VK_OEM_8: a key that types nothing here, so what follows it is all it typed
        self.same("half a character alone", self.post((WM_CHAR, 0xD83D, 1)), [])
        self.same("and the other half", self.post((WM_CHAR, 0xDE00, 1)), [("000", 0, 0, "😀")])
        self.same("a dead key", self.post((WM_KEYDOWN, other, 1), (WM_DEADCHAR, 0x5E, 1)), [])
        self.same("and the letter it changes", self.post((WM_KEYDOWN, other, 1), (WM_CHAR, 0xE2, 1)), [("000", 0, 0, "â")])
        self.same("a dead key before another letter is one event",
                  self.post((WM_KEYDOWN, other, 1), (WM_CHAR, 0x5E, 1), (WM_CHAR, 0x78, 1)), [("000", 120, 120, "^x")])
        self.same("a key an input method takes", self.post((WM_KEYDOWN, 0xE5, 1)), [])
        self.same("what it makes of it", self.post((WM_CHAR, 0x6F22, 1)), [("000", 0, 0, "漢")])

    # ---- The pointer ----

    def pointer(self):
        spot = lambda e: (e["event"], int(e["x"]), int(e["y"]), e["button"])  # noqa: E731
        at = ("xdotool", "mousemove", "--window", self.window)
        run(*at, 200, 210)
        self.same("a motion", [spot(e) for e in self.runner.events()][-1:], [("motion", 200, 210, "none")])
        for number, name in ((1, "left"), (2, "middle"), (3, "right")):
            run("xdotool", "click", number)
            self.same(name, [spot(e) for e in self.runner.events()], [("down", 200, 210, name), ("up", 200, 210, name)])
        for number, name in ((4, "wheel_up"), (5, "wheel_down")):
            run("xdotool", "click", number)
            self.same(name, [spot(e) for e in self.runner.events()], [("wheel", 200, 210, name)])
        run(*at, 300, 300, "mousedown", 1, "mousemove", "--window", self.window, 1300, -20, "mouseup", 1)
        self.same("a button held outside the window", [spot(e) for e in self.runner.events(kinds=("down", "up"))],
                  [("down", 300, 300, "left"), ("up", 1300, -20, "left")])
        x, y = self.screen.place(self.window)
        place = (y + 40) << 16 | (x + 30)
        for _ in range(2):
            self.runner.step(13, WM_MOUSEWHEEL, 50 << 16, place)
        self.same("less than a step of the wheel", self.runner.events(kinds=("wheel",)), [])
        self.runner.step(13, WM_MOUSEWHEEL, 50 << 16, place)
        self.same("the rest of it", [spot(e) for e in self.runner.events(kinds=("wheel",))], [("wheel", 30, 40, "wheel_up")])

    # ---- The clipboard ----

    @staticmethod
    def woken_desktop():
        """Wine's desktop process sends what it asked of the X server when something reaches it: a new keyboard map goes
        to every client."""
        for layout in ("tr", "us"):
            run("setxkbmap", layout)
            time.sleep(0.2)

    def copy(self, text):
        said = text.encode()
        self.runner.step(7, len(said), *said)
        self.same("the window owns the clipboard at once", self.runner.step(4, 0), ["owns=1"])
        self.same("the program is asked for the text", [e["event"] for e in self.runner.events(kinds=("sel_request",))],
                  ["sel_request"])
        self.same("and owns it after that", self.runner.step(4, 1), ["owns=1"])

    def pasted(self, which=0):
        self.runner.step(5, which)
        return [text_of(e) for e in self.runner.events(kinds=("sel_told",))]

    def clipboard(self):
        text = "bir\nışİ عربي 😀\n\nson"
        self.copy(text)
        self.same("this program pastes what it copied", self.pasted(), [text])
        self.runner.step(7, 3, *b"abc")
        self.runner.step(5, 1)
        self.same("the primary selection", [text_of(e) for e in self.runner.events(kinds=("sel_told",))], ["abc"])
        self.same("and it leaves the clipboard alone", self.pasted(), [text])
        if not shutil.which("xclip"):
            print("event=clipboard_exchange status=not_run reason=no_xclip")
            return
        self.same("another program pastes it", self.outside(), text.encode())
        picture = b"\x89PNG\r\n\x1a\n" + bytes(range(256))
        self.runner.step(7, len(picture), *picture)
        self.runner.step(4, 0)
        self.runner.events()
        self.same("a picture is no text", self.outside("PNG"), picture)
        other = "dışarıdan\r\nعربي 😀\n"
        with subprocess.Popen(["xclip", "-i", "-selection", "clipboard"], stdin=subprocess.PIPE) as giver:
            giver.stdin.write(other.encode())
        wanted = [other.replace("\r\n", "\n")]
        for _ in range(10):
            time.sleep(0.3)
            self.woken_desktop()
            self.runner.events()
            if (got := self.pasted()) == wanted:
                break
        self.same("what another program copied", got, wanted)

    def outside(self, form="UTF8_STRING"):
        """The clipboard as another program of the display gets it, once Wine has offered it there. Wine gives out a new
        form only after it was asked what forms there are."""
        for _ in range(10):
            self.woken_desktop()
            got = [run("xclip", "-o", "-selection", "clipboard", "-t", t).stdout for t in ("TARGETS", form)][1]
            if got:
                break
        return got

    # ---- At rest, and at the end ----

    def rest(self):
        self.runner.events()
        self.same("five seconds with nothing to do", self.runner.step(9, 5000), ["idle woken=0"])
        self.same("a wake", self.runner.step(10, 0), ["wake before=0 set=1 reset=0"])
        self.same("a wake that broke is let go", self.runner.step(11, 0), ["broken first=-1 second=0"])

    def left_behind(self):
        self.runner.step(16, 5)
        before = self.runner.step(8, 0)
        self.runner.step(6, 1000)
        self.runner.step(16, 200)
        self.same("objects after 1000 frames and 200 sizes", self.runner.step(8, 0), before)
        print("objects", *before)

    def session(self):
        self.same("the session may end", self.runner.step(14, WM_QUERYENDSESSION, 0, 0), ["answer=1"])
        self.runner.step(14, WM_ENDSESSION, 0, 0)
        self.same("it does not after all", self.runner.running, True)
        self.runner.step(14, WM_ENDSESSION, 1, 0)
        self.same("it does", self.runner.running, False)
        self.closed()

    def closed(self):
        self.same("nothing is left of the program", self.runner.end(), (["live=0"], 0))

    def last(self):
        self.runner.step(13, WM_CLOSE, 0, 0)
        self.same("the button that closes", [e["event"] for e in self.runner.events(kinds=("close",))], ["close"])
        run("xdotool", "keydown", ALT, "key", 70, "keyup", ALT)
        self.same("Alt and F4", [e["event"] for e in self.runner.events(kinds=("close",))], ["close"])
        self.copy("kalan metin")
        self.closed()
        if shutil.which("xclip"):
            self.same("the clipboard once the program is gone", self.outside().decode(), "kalan metin")

    def all(self):
        for part in (self.frames, self.sizes, self.dragged_edge, self.rest, self.left_behind, self.session):
            part()
            print(f"event={part.__name__} status=ok", flush=True)
        self.open()
        for part in (self.layouts, self.posted_keys, self.pointer, self.clipboard, self.last):
            part()
            print(f"event={part.__name__} status=ok", flush=True)


def main():
    exe, wine = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ""
    if os.environ.get("DISPLAY", "").split(".")[0] in ("", ":0") or not shutil.which(wine) or not shutil.which("xdotool"):
        print("event=w32_window status=skipped reason=no_test_display_or_wine_or_xdotool")
        return 77
    screen = Screen(shutil.which("xdotool"), os.environ["DISPLAY"])     # held: the server starts over without a client
    if not screen.dpy:
        print("event=w32_window status=skipped reason=no_display")
        return 77
    server = pathlib.Path(shutil.which(wine)).with_name("wineserver")
    with tempfile.TemporaryDirectory(prefix="anthracite-w32-") as work:
        os.environ.update(WINEPREFIX=work + "/prefix", HOME=work, WINEDLLOVERRIDES="mscoree,mshtml=", LC_ALL="C.UTF-8")
        os.environ.setdefault("WINEDEBUG", "-all")
        with open(work + "/log", "w+") as log:
            try:
                for command in ((wine, "wineboot", "-i"), (server, "-k"), (server, "-w")):
                    subprocess.run(command, stdout=log, stderr=log, timeout=120)
                test = Test(exe, wine, screen, log)
                test.all()
            except BaseException:
                log.seek(0)
                print(log.read()[-3000:])
                raise
            finally:
                run("setxkbmap", "us")
                subprocess.run([server, "-k"], timeout=30)
                subprocess.run([server, "-w"], timeout=30)
    print(f"event=w32_window status=ok checks={test.done}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
