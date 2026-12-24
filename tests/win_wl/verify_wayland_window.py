"""The Wayland window (src/win_wl) as a compositor sees it (tests/win_wl/fake_compositor.py, in this process): how
it opens, its sizes and scales, every kind of input, the text its keys type, its selections in both directions,
frames, and what ends it: a closed window, a signal, a compositor that is gone or says something wrong. No display
is needed.

usage: verify_wayland_window.py <wl_window_contracts> [name of a scenario ...]
"""
import os
import pathlib
import re
import resource
import select
import signal
import struct
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from fake_compositor import EVERYTHING, Broken, Compositor  # noqa: E402

KEYMAPS = pathlib.Path(__file__).parents[1] / "win" / "data"
WAIT, NEXT, TAKE, OWN, PASTE, TEXT, IMAGE, WAKE, WATCH, STATE, END = 1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12
FRAME, PENDING, CARD, STOP, CARD_FRAME = 13, 14, 15, 16, 17
CLIPBOARD, PRIMARY = 0, 1
PNG = b"\x89PNG\r\n\x1a\n"
SHIFT, CONTROL, ALT = 1, 4, 8
LEFT, RIGHT, MIDDLE = 0x110, 0x111, 0x112
XRGB = 0x34325258
MAXIMIZED, FULLSCREEN, ACTIVATED = 1, 2, 4      # xdg_toplevel.state
SCENARIOS = []


def scenario(function):
    SCENARIOS.append(function)
    return function


def text(n):
    """The contents of n bytes the runner offers."""
    return bytes(32 + k % 95 for k in range(n, 0, -1))


def digest(content):
    """What the runner tells of a paste."""
    total = 0
    for byte in content:
        total = (total * 31 + byte) % 65521
    return total


class Program:
    """The program with the window (tests/win_wl/wl_window_contracts.dats)."""

    def __init__(self, exe, environment, fds=()):
        """exe is the program's path, or a list of it and what it is told on its command line."""
        self.log, self.lines, self.rest = [], [], b""
        place = {**os.environ, "LC_ALL": "C", **environment}
        command = [exe] if isinstance(exe, str) else exe
        self.process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, pass_fds=fds,
                                        env={k: v for k, v in place.items() if v is not None})
        os.set_blocking(self.process.stdout.fileno(), False)
        self.first = self.line()

    def others_turn(self, wait, beside):
        """What else goes on while the program does."""
        select.select(beside, [], [], wait)

    def turn(self, wait=0.002):
        self.others_turn(wait, [self.process.stdout] if self.process.poll() is None else [])
        try:
            data = os.read(self.process.stdout.fileno(), 65536)
        except BlockingIOError:
            return
        self.rest += data
        *whole, self.rest = self.rest.split(b"\n")
        for line in whole:
            line = line.decode(errors="replace")
            (self.log if re.match(r"event=\w+ status=", line) else self.lines).append(line)

    def until(self, holds, seconds=10, what=""):
        end = time.monotonic() + seconds
        while not (found := holds()):
            assert time.monotonic() < end, f"not in time: {what or holds} log={self.log[-5:]} lines={self.lines}"
            self.turn()
        return found

    def reach(self, holds, what="", seconds=10):
        """The window goes on, without taking an event, until the compositor has seen it."""
        end = time.monotonic() + seconds
        while not (found := holds()):
            assert time.monotonic() < end, f"not in time: {what} log={self.log[-5:]}"
            self.told(PENDING)
            self.turn()
        return found

    def line(self, seconds=20):
        self.until(lambda: self.lines, seconds, "a line")
        return self.lines.pop(0)

    def ask(self, what, number=0):
        self.process.stdin.write(f"{what} {number}\n".encode())
        self.process.stdin.flush()

    def told(self, what, number=0):
        self.ask(what, number)
        return self.line()

    def news(self, ms):
        """Whether an event is there, within so many milliseconds. A wait also ends with a part of something."""
        end = time.monotonic() + ms / 1000
        while self.told(PENDING) == "pending=0":
            left = int((end - time.monotonic()) * 1000)
            if left <= 0:
                return False
            said = self.told(WAIT, left)
            assert re.fullmatch(r"ready=\d+", said), said
        return True

    def next(self, ms=10000):
        """The next event there is, as a dictionary of its words."""
        assert self.news(ms), f"no event in {ms} ms; log={self.log[-5:]}"
        said = self.told(NEXT)
        words, _, typed = said.partition(" typed=")
        fields = dict(word.split("=") for word in words.split())
        if typed:
            fields["typed"] = bytes(int(b) for b in typed.split()[1:])
        return fields

    def expect(self, kind, **fields):
        event = self.next()
        said = {"event": kind, **{k: str(v) if isinstance(v, int) else v for k, v in fields.items()}}
        assert {k: event.get(k) for k in said} == said, (event, said)
        return event

    def quiet(self, ms=60):
        """Nothing is told, and nothing comes for a while."""
        assert not self.news(ms), self.told(NEXT)

    def ends(self, live=0, stop=True):
        """The program ends as it should, and left nothing behind."""
        if stop:
            self.ask(END)
            assert self.line() == "end=asked"
        assert self.line() == f"live={live}"
        while self.process.poll() is None:
            self.turn()
        assert self.process.returncode == 0, self.process.returncode

    def close(self):
        if self.process.poll() is None:
            self.process.kill()
        self.process.wait()
        self.process.stdin.close()
        self.process.stdout.close()


class Window(Program):
    """The program, and the compositor it talks to."""

    def __init__(self, exe, offered=None, environment=None, opens=True, fds=(), **ways):
        self.directory = tempfile.TemporaryDirectory(prefix="wl")
        self.compositor = Compositor(self.directory.name, offered, **ways)
        name = self.compositor.name
        if ways.get("absolute"):
            name = os.path.join(self.directory.name, name)
        super().__init__(exe, {"XDG_RUNTIME_DIR": self.directory.name, "WAYLAND_DISPLAY": name,
                               **(environment or {})}, fds)
        if opens:
            assert self.first.startswith("window=open"), (self.first, self.log)

    def others_turn(self, wait, beside):
        self.compositor.turn(wait, beside)

    def settled(self):
        """The compositor has everything the window has to say, and the window what the compositor said."""
        self.told(PENDING)
        self.turn()

    def begun(self):
        """The first size is taken and a first frame shown."""
        size = self.expect("resize")
        self.shows(0x112233)
        return int(size["x"]), int(size["y"])

    def shows(self, colour):
        """A frame of the colour, drawn as the program does: again after a KindExpose when it could not be shown.
        What the compositor has of it."""
        frames = len(self.compositor.frames)
        while not (said := self.told(FRAME, colour)).startswith("frame=shown"):
            self.expect("expose")
        self.reach(lambda: len(self.compositor.frames) > frames, "a frame")
        frame = self.compositor.frames[-1]
        assert said == "frame=shown w=%d h=%d" % frame["size"], (said, frame)
        return frame

    def focused(self, layout=None):
        """The keyboard is here, with a map, and a key was pressed to have a serial."""
        c = self.compositor
        if layout is not None:
            self.keymap(layout)
        c.send(c.keyboard, "enter", c.next_serial(), c.surface, b"")
        c.send(c.keyboard, "modifiers", c.next_serial(), 0, 0, 0, 0)

    def keymap(self, layout):
        content = (KEYMAPS / f"{layout}.xkb").read_bytes() + b"\0"
        self.keymap_of(content)

    def keymap_of(self, content, size=None, fds=True):
        c = self.compositor
        fd = os.memfd_create("keymap")
        os.write(fd, content)
        c.send(c.keyboard, "keymap", 1, len(content) if size is None else size, fds=[fd] if fds else [])
        os.close(fd)

    def key(self, code, state):
        """Kernel's number of the key; 1 pressed, 0 released."""
        c = self.compositor
        c.send(c.keyboard, "key", c.next_serial(of_input=True), 0, code, state)

    def tap(self, code):
        self.key(code, 1)
        self.key(code, 0)

    def held(self, mask, locked=0, group=0):
        c = self.compositor
        c.send(c.keyboard, "modifiers", c.next_serial(), mask, 0, locked, group)

    def pointed(self, x, y):
        c = self.compositor
        c.enter_serial = c.next_serial()
        c.send(c.pointer, "enter", c.enter_serial, c.surface, x, y)
        c.send(c.pointer, "frame")

    def button(self, code, state):
        c = self.compositor
        c.send(c.pointer, "button", c.next_serial(of_input=True), 0, code, state)
        c.send(c.pointer, "frame")

    def with_serial(self):
        """A click, so that the window can offer a selection."""
        self.pointed(1, 1)
        self.button(LEFT, 1)
        self.button(LEFT, 0)
        self.expect("motion")
        self.expect("down")
        self.expect("up")

    def __enter__(self):
        return self

    def __exit__(self, kind, *_):
        self.close()
        self.compositor.close()
        self.directory.cleanup()


# ---- Opening and sizes -------------------------------------------------------------------


@scenario
def opens(exe):
    with Window(exe) as w:
        c = w.compositor
        assert w.first == "window=open w=1100 h=720", w.first
        assert (c.title, c.app_id) == ("Anthracite", "Anthracite"), (c.title, c.app_id)
        assert c.least == (640, 400), c.least
        w.expect("resize", x=1100, y=720)
        w.quiet()
        frame = w.shows(0x336699)
        assert frame["size"] == frame["shown_at"] == (1100, 720), frame
        assert frame["pixels"] == (0x336699, 0x336699), frame
        assert not c.xdg.configures
        assert w.log == [], w.log
        w.ends()


@scenario
def sizes(exe):
    with Window(exe, size=(800, 600)) as w:
        c = w.compositor
        assert w.first == "window=open w=800 h=600", w.first
        assert w.begun() == (800, 600)
        serial = c.configure(1000, 700)
        w.expect("resize", x=1000, y=700)
        frame = w.shows(1)
        assert (frame["size"], frame["acked"]) == ((1000, 700), serial), (frame, serial)
        assert not c.xdg.configures, c.xdg.configures
        # the same size again is answered without a word to the program
        c.configure(1000, 700)
        w.quiet()
        w.reach(lambda: not c.xdg.configures)
        # 0 leaves the size to the program, which keeps the one it has
        c.configure(0, 0)
        w.quiet()
        w.reach(lambda: not c.xdg.configures)
        # of many sizes the last one counts, and nothing before it is drawn
        for width in range(700, 720):
            c.configure(width, 500)
        w.expect("resize", y=500)
        while w.news(100):
            w.expect("resize", y=500)
        assert w.shows(2)["size"] == (719, 500), c.frames[-1]
        assert not c.xdg.configures, c.xdg.configures
        w.ends()


@scenario
def a_frame_of_a_size_that_is_past(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        c.configure(900, 500)
        assert w.news(1000)
        # the program has not taken the new size: its frame is still shown, at the old one
        assert w.told(FRAME, 3) == "frame=shown w=1100 h=720"
        w.reach(lambda: len(c.frames) == 2)
        assert c.frames[1]["shown_at"] == (1100, 720) and c.xdg.configures, (c.frames, c.xdg.configures)
        w.expect("resize", x=900, y=500)
        assert w.shows(4)["size"] == (900, 500), c.frames
        assert not c.xdg.configures, c.xdg.configures
        w.ends()


def configured(w, size, shown, *states):
    """The compositor asks for the size in those states, and the window gets the one that is to be shown."""
    c = w.compositor
    c.states = states
    c.configure(*size)
    w.expect("resize", x=shown[0], y=shown[1])
    assert w.shows(5)["size"] == shown, c.frames[-1]
    assert not c.xdg.configures, c.xdg.configures


@scenario
def the_size_before_it_was_enlarged(exe):
    """A compositor that leaves the size to the window when it is enlarged no more gets the one it had before."""
    with Window(exe, size=(800, 600)) as w:
        w.begun()
        configured(w, (1600, 1000), (1600, 1000), MAXIMIZED, ACTIVATED)
        configured(w, (0, 0), (800, 600), ACTIVATED)
        # from one kind to the other and back it is still the one before the first
        configured(w, (900, 500), (900, 500))
        configured(w, (1600, 1000), (1600, 1000), MAXIMIZED)
        configured(w, (1920, 1080), (1920, 1080), MAXIMIZED, FULLSCREEN)
        configured(w, (1600, 1000), (1600, 1000), MAXIMIZED)
        configured(w, (0, 0), (900, 500))
        # one length alone can be left to the window, and a size that is told counts before the one it had
        configured(w, (1600, 1000), (1600, 1000), FULLSCREEN)
        configured(w, (0, 700), (900, 700))
        configured(w, (1600, 1000), (1600, 1000), FULLSCREEN)
        configured(w, (1000, 600), (1000, 600))
        # enlarged without a size, it keeps the one it has
        w.compositor.states = [MAXIMIZED]
        w.compositor.configure(0, 0)
        w.quiet()
        w.ends()


@scenario
def enlarged_from_the_start(exe):
    """There is no size before: the window gets the one it opens with."""
    with Window(exe, size=(1600, 1000), states=[MAXIMIZED]) as w:
        assert w.begun() == (1600, 1000)
        configured(w, (0, 0), (1100, 720))
        w.ends()
    with Window(exe, size=(1600, 1000), states=[MAXIMIZED], fraction=240) as w:
        w.begun()
        configured(w, (0, 0), (1100, 720))
        w.ends()


@scenario
def fractional_scale(exe):
    with Window(exe, fraction=180) as w:
        c = w.compositor
        w.expect("resize", x=1100, y=720)
        frame = w.shows(1)
        assert (frame["size"], frame["shown_at"]) == ((1100, 720), (733, 480)), frame
        c.send(c.surface.fraction, "preferred_scale", 150)
        w.expect("resize", x=916, y=600)
        assert w.shows(2)["shown_at"] == (733, 480), c.frames
        # a place is told in the pixels of the screen
        w.pointed(100, 60)
        w.expect("motion", x=125, y=75)
        # the least size stays that of so many pixels of the screen
        assert c.least == (512, 320), c.least
        w.ends()


@scenario
def another_scale_with_the_same_pixels(exe):
    with Window(exe, fraction=240) as w:
        c = w.compositor
        w.expect("resize", x=1100, y=720)
        frame = w.shows(1)
        assert (frame["size"], frame["shown_at"]) == ((1100, 720), (550, 360)), frame
        # the frame that is shown has the pixels already: the program has nothing to draw, and the size is answered
        c.send(c.surface.fraction, "preferred_scale", 120)
        c.configure(1100, 720)
        c.together()
        w.reach(lambda: not c.xdg.configures, "the answer")
        w.reach(lambda: c.surface.dest == (1100, 720), "the size on the screen")
        w.pointed(100, 60)
        w.expect("motion", x=100, y=60)
        assert len(c.frames) == 1, c.frames
        w.ends()


@scenario
def whole_scales(exe):
    with Window(exe, preferred_scale=2) as w:
        c = w.compositor
        w.expect("resize", x=1100, y=720)
        frame = w.shows(1)
        assert (frame["size"], frame["shown_at"]) == ((1100, 720), (550, 360)), frame
        w.pointed(10.5, 20)
        w.expect("motion", x=21, y=40)
        w.ends()
    # a compositor that knows neither: the scale of the screen the window is on
    old = {**EVERYTHING, "wl_compositor": 4, "wl_output": 3}
    del old["wp_viewporter"], old["wp_fractional_scale_manager_v1"]
    with Window(exe, offered=old, output_scale=3) as w:
        c = w.compositor
        w.expect("resize")
        frame = w.shows(1)
        assert c.surface.scale == 3 and frame["size"][0] == 3 * frame["shown_at"][0], frame
        c.output_scale = 1
        c.send(c.binds["wl_output"][0], "scale", 1)
        c.send(c.binds["wl_output"][0], "done")
        w.expect("resize", x=frame["shown_at"][0], y=frame["shown_at"][1])
        assert w.shows(2)["size"] == frame["shown_at"], c.frames
        w.ends()


# ---- Input -------------------------------------------------------------------------------


@scenario
def the_pointer(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.pointed(10, 20)
        w.expect("motion", x=10, y=20)
        w.reach(lambda: c.shape == 1, "the shape of the cursor")
        c.send(c.pointer, "motion", 0, 30.75, 40.25)
        c.send(c.pointer, "frame")
        w.expect("motion", x=30, y=40, button=0, mods=0)
        for code, button in ((LEFT, 1), (MIDDLE, 2), (RIGHT, 3)):
            w.button(code, 1)
            w.expect("down", x=30, y=40, button=button)
            w.button(code, 0)
            w.expect("up", x=30, y=40, button=button)
        # a button the program knows nothing of is not told
        w.button(0x113, 1)
        w.button(0x113, 0)
        w.quiet()
        # what is held down goes up when the pointer leaves, and when the device is gone
        w.button(LEFT, 1)
        w.button(RIGHT, 1)
        w.expect("down", button=1)
        w.expect("down", button=3)
        c.send(c.pointer, "leave", c.next_serial(), c.surface)
        c.send(c.pointer, "frame")
        w.expect("up", button=1)
        w.expect("up", button=3)
        w.quiet()
        w.pointed(5, 6)
        w.button(MIDDLE, 1)
        w.expect("motion", x=5, y=6)
        w.expect("down", button=2)
        c.send(c.seat, "capabilities", 2)
        w.expect("up", button=2)
        w.reach(lambda: not c.has("wl_pointer"), "no pointer")
        c.send(c.seat, "capabilities", 3)
        w.settled()
        w.reach(lambda: c.has("wl_pointer"), "a pointer")
        w.pointed(7, 8)
        w.expect("motion", x=7, y=8)
        w.ends()


@scenario
def the_wheel(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.pointed(10, 20)
        w.expect("motion")

        def turned(*parts):
            for part in parts:
                c.send(c.pointer, "axis_value120", 0, part)
                c.send(c.pointer, "axis", 0, 0, part / 12)
                c.send(c.pointer, "frame")

        turned(120)
        w.expect("wheel", x=10, y=20, button=5)
        turned(-240)
        w.expect("wheel", button=4)
        w.expect("wheel", button=4)
        # parts of a step count when they are a whole one together
        turned(30, 30, 30)
        w.quiet()
        turned(30)
        w.expect("wheel", button=5)
        # a finger moves by lengths, 10 to a step; the other axis is nothing to the program
        for _ in range(4):
            c.send(c.pointer, "axis_source", 1)
            c.send(c.pointer, "axis", 0, 0, 5)
            c.send(c.pointer, "axis", 0, 1, 50)
            c.send(c.pointer, "frame")
        w.expect("wheel", button=5)
        w.expect("wheel", button=5)
        w.quiet()
        # more turns than the queue has room for are all told
        turned(120 * 60, 120 * 60, 120 * 60, 120 * 60, 120 * 60, 120 * 60)
        count = 0
        while w.news(200):
            assert w.next()["event"] == "wheel"
            count += 1
        assert count == 360, count
        w.ends()


@scenario
def keys(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.focused("tr")
        w.tap(30)       # a
        w.expect("key", letter=97, typed=b"a", mods=0)
        w.tap(23)       # the i without a dot
        w.expect("key", typed="ı".encode())
        w.tap(40)       # the i with one
        w.expect("key", typed=b"i")
        w.held(1)
        w.tap(40)
        w.expect("key", typed="İ".encode(), mods=SHIFT)
        w.tap(26)
        w.expect("key", typed="Ğ".encode(), mods=SHIFT)
        w.held(0)
        w.tap(105)      # an arrow types nothing
        w.expect("key", key=257, typed=b"", letter=0)
        w.held(4)
        w.tap(46)       # Ctrl+C
        w.expect("key", letter=99, mods=CONTROL)
        w.held(0)
        # caps lock is no modifier the program is told of
        w.held(0, locked=2)
        w.tap(30)
        w.expect("key", typed=b"A", mods=0)
        w.held(0)
        # a dead accent is told of when the letter after it is there
        w.held(0x80)    # AltGr
        w.tap(26)       # the dead umlaut
        w.held(0)
        w.quiet()
        w.tap(24)       # o
        w.expect("key", typed="ö".encode())
        w.quiet()
        w.ends()


@scenario
def a_held_key_types_again(exe):
    with Window(exe, repeats=(50, 120)) as w:
        c = w.compositor
        w.begun()
        w.focused("tr")
        w.key(30, 1)
        w.expect("key", typed=b"a")
        start = time.monotonic()
        w.expect("key", typed=b"a")
        first = time.monotonic() - start
        assert 0.08 < first < 0.4, first
        start = time.monotonic()
        for _ in range(10):
            w.expect("key", typed=b"a")
        ten = time.monotonic() - start
        assert 0.12 < ten < 1, ten
        # another key takes over, and a modifier does not
        w.key(48, 1)
        said = w.next()
        while said["typed"] == b"a":
            said = w.next()
        assert said["typed"] == b"b", said
        w.key(42, 1)
        w.held(1)
        said = w.next()
        while said["typed"] != b"B":
            assert said["typed"] in (b"b", b""), said
            said = w.next()
        w.key(48, 0)
        w.settled()
        w.told(TAKE)
        w.quiet(200)
        # none after the keyboard went elsewhere
        w.key(30, 1)
        w.expect("key")
        c.send(c.keyboard, "leave", c.next_serial(), c.surface)
        w.settled()
        w.told(TAKE)
        w.quiet(200)
        w.ends()


@scenario
def no_key_repeats_at_rate_0(exe):
    with Window(exe, repeats=(0, 100)) as w:
        w.begun()
        w.focused("us_intl")
        w.key(30, 1)
        w.expect("key", typed=b"a")
        w.quiet(300)
        w.ends()


@scenario
def maps_that_are_none(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.focused()
        reasons = []
        for content, size, reason in (
                (b"xkb_keymap {", None, "malformed"), (b"", 0, "empty"), (b"abc", 4000, "shorter_than_told"),
                (b"x" * 10, 1 << 30, "too_long")):
            w.keymap_of(content, size)
            w.tap(30)
            w.expect("key", typed=b"a")
            reasons.append(f"event=keyboard_map status=rejected reason={reason} fallback=us")
        assert w.log == reasons, w.log
        w.keymap("tr")
        w.tap(23)
        w.expect("key", typed="ı".encode())
        w.ends()


# ---- Selections --------------------------------------------------------------------------


def read_whole(w, fd, seconds=20, piece=65536):
    """What the window writes into the pipe, to its end."""
    content, end = b"", time.monotonic() + seconds
    while True:
        assert time.monotonic() < end, f"{len(content)} bytes came"
        try:
            data = os.read(fd, piece)
        except BlockingIOError:
            w.told(PENDING)
            w.turn()
            continue
        if not data:
            os.close(fd)
            return content
        content += data


TEXT_FORMS = {"text/plain;charset=utf-8", "UTF8_STRING", "text/plain", "TEXT", "STRING"}


@scenario
def offers_text(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.with_serial()
        w.told(TEXT, 1000)
        w.told(OWN, CLIPBOARD)
        assert "clipboard=true primary=false" in w.told(STATE)
        w.expect("asked")
        source = w.reach(lambda: c.selection["clipboard"])
        assert TEXT_FORMS <= set(source.forms), source.forms
        for form in source.forms:
            pipe = c.ask("clipboard", form)
            w.expect("asked")
            assert read_whole(w, pipe) == text(1000), form
        # what there is no such form of is an empty answer
        pipe = c.ask("clipboard", "image/png")
        w.expect("asked")
        assert read_whole(w, pipe) == b""
        # offered once more: another source, and the one before is gone
        w.told(TEXT, 10)
        w.told(OWN, CLIPBOARD)
        w.expect("asked")
        w.reach(lambda: c.selection["clipboard"] not in (None, source))
        assert not source.alive
        w.quiet()
        pipe = c.ask("clipboard", "text/plain")
        w.expect("asked")
        assert read_whole(w, pipe) == text(10)
        # another program offers one
        c.offer("clipboard", ["text/plain"])
        w.expect("lost")
        assert "clipboard=false" in w.told(STATE)
        w.quiet()
        w.ends()


@scenario
def offers_an_image(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.with_serial()
        w.told(IMAGE, 300000)
        w.told(OWN, CLIPBOARD)
        w.expect("asked")
        source = w.reach(lambda: c.selection["clipboard"])
        assert source.forms == ["image/png"], source.forms
        pipe = c.ask("clipboard", "image/png")
        w.expect("asked")
        assert read_whole(w, pipe) == PNG + text(300000)
        pipe = c.ask("clipboard", "text/plain")
        w.expect("asked")
        assert read_whole(w, pipe) == b""
        w.ends()


@scenario
def offers_the_selected_text(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.with_serial()
        w.told(TEXT, 77)
        w.told(OWN, PRIMARY)
        w.expect("asked")
        w.reach(lambda: c.selection["primary"])
        assert c.selection["clipboard"] is None
        assert "clipboard=false primary=true" in w.told(STATE)
        pipe = c.ask("primary", "UTF8_STRING")
        w.expect("asked")
        assert read_whole(w, pipe) == text(77)
        offer = c.offer("primary", ["text/plain;charset=utf-8"])
        w.expect("lost")
        w.told(PASTE, PRIMARY)
        form, fd = w.reach(lambda: offer.asked)[0]
        assert form == "text/plain;charset=utf-8", form
        os.write(fd, b"seen")
        os.close(fd)
        w.expect("told", bytes=4, sum=digest(b"seen"))
        w.ends()


@scenario
def much_is_offered_and_read_slowly(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.with_serial()
        n = 4 << 20
        w.told(TEXT, n)
        w.told(OWN, CLIPBOARD)
        w.expect("asked")
        w.reach(lambda: c.selection["clipboard"])
        slow, fast = c.ask("clipboard", "text/plain"), c.ask("clipboard", "UTF8_STRING")
        w.expect("asked")
        w.expect("asked")
        # nobody reads yet: the window goes on
        w.pointed(3, 4)
        w.expect("motion", x=3, y=4)
        assert read_whole(w, fast) == text(n)
        # one that goes away half way is no harm to the window
        assert os.read(slow, 4096) == text(n)[:4096]
        os.close(slow)
        w.quiet()
        pipe = c.ask("clipboard", "text/plain")
        w.expect("asked")
        assert read_whole(w, pipe) == text(n)
        w.ends()


@scenario
def a_reader_that_stopped_is_given_up(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.with_serial()
        w.told(TEXT, 1 << 20)
        w.told(OWN, CLIPBOARD)
        w.expect("asked")
        w.reach(lambda: c.selection["clipboard"])
        pipe = c.ask("clipboard", "text/plain")
        w.expect("asked")
        start = time.monotonic()
        w.reach(lambda: w.log, "the pipe is given up")
        assert 4 < time.monotonic() - start < 8 and w.log == ["event=selection_write status=failed reason=timeout"], w.log
        os.set_blocking(pipe, True)
        while os.read(pipe, 65536):
            pass
        os.close(pipe)
        w.ends()


@scenario
def offers_before_there_is_a_serial(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.told(TEXT, 5)
        w.told(OWN, CLIPBOARD)
        w.expect("asked")
        w.quiet()
        assert c.selection["clipboard"] is None and "clipboard=true" in w.told(STATE)
        # the first input brings one
        w.focused("us_intl")
        w.tap(30)
        w.expect("asked")
        w.reach(lambda: c.selection["clipboard"])
        w.expect("key", typed=b"a")
        w.ends()


@scenario
def pastes(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        # nothing is offered: a paste of nothing
        w.told(PASTE, CLIPBOARD)
        w.expect("told", bytes=0)
        # the best form that is offered is asked for
        for forms, best in (
                (["TARGETS", "STRING", "text/plain", "UTF8_STRING", "text/plain;charset=utf-8"], "text/plain;charset=utf-8"),
                (["text/plain", "text/plain;charset=UTF-8"], "text/plain;charset=UTF-8"), (["STRING", "TEXT"], "TEXT"),
                (["STRING"], "STRING")):
            offer = c.offer("clipboard", forms)
            w.quiet(20)
            w.told(PASTE, CLIPBOARD)
            form, fd = w.reach(lambda: offer.asked)[0]
            assert form == best, (form, best)
            content = "şğı ".encode() * 5000
            os.write(fd, content[:7])
            w.told(PENDING)
            os.write(fd, content[7:])
            os.close(fd)
            w.expect("told", bytes=len(content), sum=digest(content))
        # one the program cannot read
        offer = c.offer("clipboard", ["image/png", "text/html"])
        w.quiet(20)
        w.told(PASTE, CLIPBOARD)
        w.expect("told", bytes=0)
        assert not offer.asked
        # the offers before were let go
        assert [o.alive for o in c.offers] == [False] * 4 + [True], c.offers
        w.ends()


@scenario
def pastes_as_much_as_is_read(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        for size in (4 << 20, (4 << 20) + 100000):
            offer = c.offer("clipboard", ["UTF8_STRING"])
            w.quiet(20)
            w.told(PASTE, CLIPBOARD)
            _, fd = w.reach(lambda: offer.asked)[0]
            os.set_blocking(fd, False)
            content, sent = text(size), 0
            while sent < size:
                try:
                    sent += os.write(fd, content[sent:sent + 65536])
                except BlockingIOError:
                    w.told(PENDING)
                except BrokenPipeError:
                    break
            os.close(fd)
            read = content[:4 << 20]
            w.expect("told", bytes=len(read), sum=digest(read))
        w.ends()


@scenario
def a_writer_that_stops_is_given_up(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        offer = c.offer("clipboard", ["UTF8_STRING"])
        w.quiet(20)
        w.told(PASTE, CLIPBOARD)
        w.told(PASTE, CLIPBOARD)
        _, fd = w.reach(lambda: offer.asked)[0]
        os.write(fd, b"half")
        # the window goes on meanwhile, and does not spin
        w.pointed(3, 4)
        w.expect("motion")
        start = time.monotonic()
        w.expect("told", bytes=0)
        assert 3 < time.monotonic() - start < 8, time.monotonic() - start
        assert w.log == ["event=selection_read status=failed reason=timeout"], w.log
        os.close(fd)
        # the second paste comes after it
        _, fd = w.reach(lambda: offer.asked[1:])[0]
        os.write(fd, b"whole")
        os.close(fd)
        w.expect("told", bytes=5, sum=digest(b"whole"))
        w.ends()


@scenario
def pastes_what_it_offers_itself(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        for serial in (False, True):
            if serial:
                w.pointed(1, 1)
                w.button(LEFT, 1)
                w.button(LEFT, 0)
                while w.news(50):
                    w.next()
            w.told(TEXT, 100000)
            w.told(OWN, CLIPBOARD)
            w.expect("asked")
            w.told(PASTE, CLIPBOARD)
            w.expect("asked")
            w.expect("told", bytes=100000, sum=digest(text(100000)))
            w.told(IMAGE, 50)
            w.told(OWN, CLIPBOARD)
            w.expect("asked")
            w.told(PASTE, CLIPBOARD)
            w.expect("asked")
            w.expect("told", bytes=0)
        assert c.selection["clipboard"] is not None
        w.ends()


@scenario
def no_primary_selection(exe):
    offered = dict(EVERYTHING)
    del offered["zwp_primary_selection_device_manager_v1"]
    with Window(exe, offered=offered) as w:
        w.begun()
        assert w.log == ["event=primary_selection status=missing reason=not_offered"], w.log
        w.told(PASTE, PRIMARY)
        w.expect("told", bytes=0)
        # it is still there for the window itself
        w.told(TEXT, 9)
        w.told(OWN, PRIMARY)
        w.expect("asked")
        w.told(PASTE, PRIMARY)
        w.expect("asked")
        w.expect("told", bytes=9, sum=digest(text(9)))
        w.ends()


# ---- Frames ------------------------------------------------------------------------------


@scenario
def no_frame_is_lost(exe):
    with Window(exe, gives_back=False) as w:
        c = w.compositor
        w.begun()
        assert w.shows(2)["pixels"][0] == 2
        # what is on its way comes first: the number of an object that is free again is something given back too
        w.quiet()
        # every buffer is read by the compositor: the program draws again when one comes back
        assert w.told(FRAME, 3) == "frame=no_place w=1100 h=720"
        w.quiet()
        c.release()
        w.expect("expose")
        w.quiet()
        assert w.shows(3)["pixels"][0] == 3
        w.ends()


@scenario
def a_compositor_that_does_not_listen(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.shows(2)          # both places have their memory
        w.quiet()
        c.reads = False
        # every ping wants an answer: the socket fills, and then the window takes no more questions
        pings = 60000
        for k in range(0, pings, 100):
            for serial in range(k, k + 100):
                c.send(c.one("xdg_wm_base"), "ping", serial)
            c.together()
        quiet = 0
        while quiet < 50:
            waits = sum(len(data) for data, _ in c.waiting)
            w.told(PENDING)
            quiet = quiet + 1 if sum(len(data) for data, _ in c.waiting) == waits else 0
        assert waits > 0, "the socket was never full"
        # the window goes on, does not spin, and its frame comes later
        said = w.told(FRAME, 7)
        assert said == "frame=later w=1100 h=720", said
        spent = cpu_seconds(w.process.pid)
        w.quiet(500)
        spent = cpu_seconds(w.process.pid) - spent
        assert spent < 0.2, spent
        c.reads = True
        w.reach(lambda: len(c.pongs) == pings, "every answer", 30)
        assert c.pongs == list(range(pings))
        w.expect("expose")
        assert w.shows(7)["pixels"][0] == 7
        assert w.log == [], w.log
        w.ends()


def without_memory(w):
    """The program gets no memory any more beyond what it has; what the limit was before is given back."""
    pid = w.process.pid
    before = resource.prlimit(pid, resource.RLIMIT_AS)
    pages = int(pathlib.Path(f"/proc/{pid}/statm").read_text().split()[0])
    resource.prlimit(pid, resource.RLIMIT_AS, (pages * resource.getpagesize(), before[1]))
    return before


def refused_until(w, pauses):
    """Every frame is refused, and the window asks for the next one after those seconds, more or less."""
    for pause in pauses:
        assert w.told(FRAME, 3).startswith("frame=no_memory"), w.log
        start = time.monotonic()
        w.expect("expose")
        took = time.monotonic() - start
        assert pause - 0.02 <= took < pause + 0.2, (pause, took)


@scenario
def no_memory_for_the_first_frame(exe):
    """The compositor has nothing to give back: the window tries again by itself, less and less often."""
    with Window(exe) as w:
        c = w.compositor
        w.expect("resize")
        w.quiet()
        before = without_memory(w)
        spent = cpu_seconds(w.process.pid)
        refused_until(w, (0.25, 0.5, 1))
        spent = cpu_seconds(w.process.pid) - spent
        assert spent < 0.2, spent
        assert w.log == [], w.log
        resource.prlimit(w.process.pid, resource.RLIMIT_AS, before)
        w.shows(3)
        # it has its frame: nothing wakes it any more
        assert w.told(WAIT, 700) == "ready=0"
        w.quiet()
        # another time is counted from the start
        c.configure(900, 500)
        w.expect("resize")
        before = without_memory(w)
        refused_until(w, (0.25,))
        resource.prlimit(w.process.pid, resource.RLIMIT_AS, before)
        w.shows(4)
        assert w.log == [], w.log
        w.ends()


@scenario
def no_memory_for_long(exe):
    """It is told once, and tried on at the longest pause."""
    with Window(exe) as w:
        w.expect("resize")
        w.quiet()
        before = without_memory(w)
        refused_until(w, (0.25, 0.5, 1, 2, 4, 4))
        assert w.log == ["event=frame_wait status=long reason=no_buffer waited_ms=3750 fallback=try_every_4000_ms"], w.log
        resource.prlimit(w.process.pid, resource.RLIMIT_AS, before)
        w.shows(3)
        w.ends()


def cpu_seconds(pid):
    """What the process has used of the processor."""
    fields = pathlib.Path(f"/proc/{pid}/stat").read_text().rpartition(")")[2].split()
    return (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")


@scenario
def the_cursor_without_shapes(exe):
    offered = dict(EVERYTHING)
    del offered["wp_cursor_shape_manager_v1"]
    with Window(exe, offered=offered, fraction=180) as w:
        c = w.compositor
        w.begun()
        w.pointed(10, 10)
        w.expect("motion")
        cursor = w.reach(lambda: c.cursor, "a cursor")
        surface = cursor["surface"]
        picture = surface.shown
        assert cursor["hot"] == (0, 0) and surface.dest == (24, 24), (cursor, surface.dest)
        assert (picture.w, picture.h) == (36, 36), (picture.w, picture.h)
        assert c.pixel(picture, 0) == 0xFF000000 and c.pixel(picture, 35) == 0, "the tip and the corner"
        inside = [c.pixel(picture, n) for n in range(36 * 36)]
        assert inside.count(0xFFFFFFFF) > 50 and set(inside) == {0, 0xFF000000, 0xFFFFFFFF}, set(inside)
        # another scale has another picture
        c.send(c.surface.fraction, "preferred_scale", 240)
        w.expect("resize")
        w.reach(lambda: surface.shown.w == 48, "the cursor at the scale 2")
        w.ends()


def table(*rows):
    return b"".join(struct.pack("=IIQ", *row) for row in rows)


@scenario
def the_graphics_card(exe):
    device, other = struct.pack("=Q", 0xE200), struct.pack("=Q", 0xE280)
    rows = [(XRGB, 0, 0x0100000000000002), (0x34325241, 0, 1), (XRGB, 0, 0), (XRGB, 0, 7), (XRGB, 0, 0x00FFFFFFFFFFFFFF)]
    # what is only for another device, or beyond the table, is no use
    card = (table(*rows), device, [(other, [3]), (device, [0, 1, 2, 900]), (device, [4, 0])])
    with Window(exe, card=card) as w:
        w.expect("resize")
        said = w.told(CARD, XRGB)
        assert said == f"card={0xE200} modifiers= {0x0100000000000002} 0 {0x00FFFFFFFFFFFFFF}", said
        c = w.compositor
        for colour in (1, 2):
            frames = len(c.frames)
            assert w.told(CARD_FRAME, XRGB) == "card_frame=shown w=1100 h=720"
            w.reach(lambda: len(c.frames) > frames, "a frame of the card")
            assert c.frames[-1]["card"] == (XRGB, {0: (64, 4400, 0x0100000000000002)}), c.frames[-1]
            # the compositor reads it until another frame is there
            assert w.told(CARD_FRAME, XRGB) == "card_frame=no_buffer w=1100 h=720"
            w.shows(colour)
            w.settled()
        assert not c.fds
        w.ends()
    # a compositor that cannot read the buffer after all
    with Window(exe, card=card, imports=False) as w:
        w.expect("resize")
        w.told(CARD, XRGB)
        assert w.told(CARD_FRAME, XRGB).startswith("card_frame=shown")
        w.reach(lambda: w.log, "the end")
        lost(w, "buffer_not_imported")
    with Window(exe, offered={**EVERYTHING, "zwp_linux_dmabuf_v1": 3}) as w:
        w.expect("resize")
        assert w.told(CARD, XRGB) == "card=none"
        w.ends()


# ---- The end -----------------------------------------------------------------------------


@scenario
def is_closed(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.pointed(1, 2)
        c.send(c.toplevel, "close")
        # what came before is told first
        w.expect("motion")
        w.expect("close")
        assert "running=true" in w.told(STATE)
        w.told(STOP)
        assert "running=false" in w.told(STATE)
        w.ends()


@scenario
def a_signal_ends_a_wait(exe):
    with Window(exe) as w:
        w.begun()
        w.told(WATCH)
        w.ask(WAIT, 20000)
        for _ in range(20):
            w.turn(0.01)
        w.process.send_signal(signal.SIGTERM)
        start = time.monotonic()
        assert w.line() == "ready=0" and time.monotonic() - start < 2
        assert w.told(STATE).startswith("stopped=true running=false")
        assert w.told(PENDING) == "pending=0"
        w.ends()


@scenario
def something_else_ends_a_wait(exe):
    mine, theirs = os.pipe()
    with Window(exe, fds=(mine,)) as w:
        w.begun()
        assert w.told(WAKE, mine) == f"wake={mine}"
        w.ask(WAIT, 20000)
        for _ in range(20):
            w.turn(0.01)
        os.write(theirs, b"!")
        assert w.line() == "ready=1"
        w.ends()
    os.close(mine)
    os.close(theirs)


@scenario
def a_ping_is_answered(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        c.send(c.one("xdg_wm_base"), "ping", 4711)
        w.reach(lambda: c.pongs == [4711])
        # in the middle of a wait too
        w.ask(WAIT, 300)
        c.send(c.one("xdg_wm_base"), "ping", 4712)
        while not w.lines:
            w.turn()
        assert c.pongs == [4711, 4712], c.pongs
        w.lines.clear()
        w.ends()


def lost(w, reason, *before):
    """The window hears of the end once, and closes in order."""
    w.expect("close")
    assert w.log == [*before, f"event=connection status=lost reason={reason} fallback=window_closes"], w.log
    assert "running=false" in w.told(STATE)
    assert w.told(PENDING) == "pending=0"
    assert w.told(FRAME, 1).startswith("frame=")
    w.told(OWN, CLIPBOARD)
    w.told(PASTE, CLIPBOARD)
    w.told(TAKE)
    assert len(w.log) == len(before) + 1, w.log
    w.ends()


@scenario
def the_compositor_goes(exe):
    with Window(exe) as w:
        w.begun()
        w.pointed(4, 4)
        w.settled()
        w.compositor.link.close()
        w.compositor.closed_by_client, w.compositor.waiting = True, []
        w.expect("motion")
        lost(w, "closed")


@scenario
def the_compositor_says_what_is_wrong(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        c.send(c.things[1], "error", c.surface, 3, "a line\nand\x07 another é")
        lost(w, "protocol_error", f"event=connection status=failed reason=protocol_error object={c.surface.id} code=3 "
             "message=a line?and? another ??")


@scenario
def what_no_compositor_says(exe):
    """Bytes that are no message of the protocol: each time the connection is given up, once and in order."""
    def message(number, opcode, words, size=None):
        return struct.pack("=II", number, (8 + len(words) if size is None else size) << 16 | opcode) + words

    for name, make in {
        "a size below that of a head": lambda c: message(c.toplevel.id, 0, b"", 4),
        "a size that is no number of words": lambda c: message(c.toplevel.id, 0, b"\0\0\0\0", 11),
        "a message that is too short": lambda c: message(c.toplevel.id, 0, b"\0\0\0\0"),
        "a name longer than its message": lambda c: message(c.registry.id, 0, struct.pack("=III", 91, 0xFFFFFFFC, 0) + b"\0" * 4),
        "a key without its words": lambda c: message(c.keyboard.id, 3, b"\0" * 8),
    }.items():
        with Window(exe) as w:
            w.begun()
            w.compositor.raw(make(w.compositor))
            w.reach(lambda: w.log, name)
            lost(w, "unreadable_message")
    # what it says to objects that are not there, or says in a version to come, is passed over
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        for number in (0, 63, 64, 4000, 0xFEFFFFFF, 0xFF000000, 0xFF00001F, 0xFFFFFFFF):
            c.raw(message(number, 0, b"\0" * 12))
        c.raw(message(c.toplevel.id, 77, b"\0" * 40))
        c.raw(message(c.pointer.id, 65535, b""))
        # a list the window does not read may say of itself what it likes
        c.raw(message(c.toplevel.id, 0, struct.pack("=iiI", 800, 600, 1 << 20)))
        w.quiet()
        w.pointed(1, 1)
        w.expect("motion")
        w.ends()


@scenario
def a_map_without_its_file(exe):
    with Window(exe) as w:
        w.begun()
        w.keymap_of(b"nothing", fds=False)
        lost(w, "missing_descriptor")


@scenario
def messages_in_pieces(exe):
    for piece in (1, 3):
        with Window(exe, piece=piece) as w:
            c = w.compositor
            w.begun()
            w.focused()
            w.pointed(9, 8)
            w.tap(30)
            c.offer("clipboard", ["text/plain"])
            w.expect("motion", x=9, y=8)
            w.expect("key", typed=b"a")
            w.told(PASTE, CLIPBOARD)
            _, fd = w.reach(lambda: c.offers[0].asked)[0]
            os.write(fd, b"in pieces")
            os.close(fd)
            w.expect("told", bytes=9, sum=digest(b"in pieces"))
            w.ends()


@scenario
def messages_all_at_once(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.with_serial()
        w.told(TEXT, 100)
        w.told(OWN, CLIPBOARD)
        w.expect("asked")
        w.reach(lambda: c.selection["clipboard"])
        # two descriptors among many messages: each goes to the one it belongs to
        w.focused("tr")
        pipe = c.ask("clipboard", "text/plain")
        for k in range(200):
            c.send(c.pointer, "motion", 0, k, k)
            c.send(c.pointer, "frame")
        w.tap(23)
        c.together()
        w.expect("asked")
        assert read_whole(w, pipe) == text(100)
        seen = []
        while (event := w.next())["event"] == "motion":
            seen.append(int(event["x"]))
        assert seen == sorted(seen) and seen[-1] == 199, seen
        assert event["typed"] == "ı".encode(), event
        w.ends()


@scenario
def a_queue_that_is_full(exe):
    """Nothing is dropped while the program takes no events: the messages wait in the socket."""
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.focused("us_intl")
        w.pointed(0, 0)
        w.expect("motion")
        for k in range(3000):
            w.tap((30, 48, 46)[k % 3])
        got = b""
        while w.news(300):
            got += w.next()["typed"]
        assert got == b"abc" * 1000, len(got)
        w.ends()


# ---- What is not there -------------------------------------------------------------------


def refused(exe, reason, **how):
    with Window(exe, opens=False, **how) as w:
        assert w.first == "window=none", w.first
        assert w.log[-1:] == [f"event=platform_open status=rejected reason={reason}"], (w.log, reason)
        while w.process.poll() is None:
            w.turn()
        assert w.process.returncode == 0


@scenario
def no_compositor(exe):
    refused(exe, "no_wayland_display", environment={"WAYLAND_DISPLAY": None})
    refused(exe, "no_wayland_display", environment={"WAYLAND_DISPLAY": ""})
    refused(exe, "no_wayland_display", environment={"XDG_RUNTIME_DIR": None})
    refused(exe, "socket_path_too_long", environment={"WAYLAND_DISPLAY": "w" * 104})
    for missing, reason in (("wl_compositor", "compositor_without_surfaces"),
                            ("wl_shm", "compositor_without_shared_memory"),
                            ("xdg_wm_base", "compositor_without_windows")):
        offered = dict(EVERYTHING)
        del offered[missing]
        refused(exe, reason, offered=offered)


@scenario
def a_named_socket(exe):
    refused(exe, "cannot_connect", environment={"WAYLAND_DISPLAY": "nobody-is-here"})
    # a path from the root on stands for itself
    with Window(exe, environment={"XDG_RUNTIME_DIR": None}, absolute=True) as w:
        w.begun()
        w.ends()


@scenario
def a_compositor_that_does_not_answer(exe):
    start = time.monotonic()
    refused(exe, "compositor_does_not_answer", answers=False)
    assert 8 < time.monotonic() - start < 14, time.monotonic() - start


@scenario
def as_little_as_there_can_be(exe):
    """Only what a window cannot be without: it opens, shows frames, and says what is missing."""
    with Window(exe, offered={"wl_compositor": 4, "wl_shm": 1, "xdg_wm_base": 1}) as w:
        w.begun()
        assert w.log == ["event=window_frame status=missing reason=no_server_side_decoration",
                         "event=primary_selection status=missing reason=not_offered"], w.log
        w.told(PASTE, CLIPBOARD)
        w.expect("told", bytes=0)
        w.ends()
    # a compositor that decorates windows but not this one
    with Window(exe, decoration=1) as w:
        w.begun()
        assert w.log == ["event=window_frame status=missing reason=no_server_side_decoration"], w.log
        w.ends()


@scenario
def a_seat_that_goes_and_comes(exe):
    with Window(exe) as w:
        c = w.compositor
        w.begun()
        w.focused("tr")
        w.with_serial()
        w.told(TEXT, 5)
        w.told(OWN, CLIPBOARD)
        w.expect("asked")
        w.reach(lambda: c.selection["clipboard"])
        w.pointed(1, 1)
        w.button(LEFT, 1)
        w.expect("motion")
        w.expect("down")
        c.send(c.registry, "global_remove", c.seat.number)
        w.expect("up", button=1)
        w.reach(lambda: not c.has("wl_seat"))
        assert not c.has("wl_pointer") and not c.has("wl_keyboard") and not c.has("wl_data_device"), c.things
        c.selection["clipboard"] = None
        c.globals[90] = ("wl_seat", 9)
        c.send(c.registry, "global", 90, "wl_seat", 9)
        w.reach(lambda: c.has("wl_keyboard") and c.has("wl_data_device"))
        # what the window offers is offered through the new seat
        w.focused("tr")
        w.tap(23)
        seen = [w.next()["event"], w.next()["event"]]
        assert sorted(seen) == ["asked", "key"], seen
        w.reach(lambda: c.selection["clipboard"])
        w.ends()


def main():
    exe, *wanted = sys.argv[1:]
    failed = 0
    for run in SCENARIOS:
        if wanted and run.__name__ not in wanted:
            continue
        start = time.monotonic()
        try:
            run(os.path.abspath(exe))
        except (AssertionError, Broken) as error:
            failed += 1
            print(f"scenario={run.__name__} status=failed {type(error).__name__}: {error}", flush=True)
            if len(wanted) == 1:
                raise
        else:
            print(f"scenario={run.__name__} status=passed seconds={time.monotonic() - start:.2f}", flush=True)
    print(f"event=wayland_window scenarios={len(wanted) or len(SCENARIOS)} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
