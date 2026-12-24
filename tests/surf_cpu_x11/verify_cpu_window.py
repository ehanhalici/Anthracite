"""Frames drawn by the processor in an X11 window (src/surf_cpu_x11), as the X server shows them: every
pixel of the window, and which rows the program sent for it.

usage: verify_cpu_window.py <cpu_window_contracts>

The picture is worked out here from the same rectangles. 77 when there is no display.
"""
import ctypes
import os
import random
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from ctypes import byref, c_char_p, c_int, c_long, c_uint, c_ulong, c_void_p

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from x_tap import Tap  # noqa: E402
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import xlib  # noqa: E402  (tests/support/xlib.py)

Z_PIXMAP, ALL_PLANES, EXPOSE, OVERRIDE_REDIRECT = 2, 0xFFFFFFFF, 12, 1 << 9
GET_SELECTION_OWNER, CREATE_PIXMAP, FREE_PIXMAP, CHANGE_CONTEXT = 23, 53, 54, 56
GROUND = 0x151515
BAND = 16               # BAND_ROWS of src/gfx_cpu/cpu_bands.sats
WIDE, HIGH = 1100, 720  # the size a window opens with


class Image(ctypes.Structure):      # the head of an XImage
    _fields_ = [("width", c_int), ("height", c_int), ("xoffset", c_int), ("format", c_int), ("data", c_void_p),
                ("byte_order", c_int), ("bitmap_unit", c_int), ("bitmap_bit_order", c_int), ("bitmap_pad", c_int),
                ("depth", c_int), ("bytes_per_line", c_int), ("bits_per_pixel", c_int)]


class Exposed(ctypes.Structure):
    _fields_ = [("type", c_int), ("serial", c_ulong), ("send_event", c_int), ("display", c_void_p),
                ("window", c_ulong), ("x", c_int), ("y", c_int), ("width", c_int), ("height", c_int),
                ("count", c_int), ("pad", c_long * 24)]


class Attributes(ctypes.Structure):     # XSetWindowAttributes
    _fields_ = [("background_pixmap", c_ulong), ("background_pixel", c_ulong), ("border_pixmap", c_ulong),
                ("border_pixel", c_ulong), ("bit_gravity", c_int), ("win_gravity", c_int), ("backing_store", c_int),
                ("backing_planes", c_ulong), ("backing_pixel", c_ulong), ("save_under", c_int),
                ("event_mask", c_long), ("do_not_propagate", c_long), ("override_redirect", c_int),
                ("colormap", c_ulong), ("cursor", c_ulong)]


class Screen:
    """This side of the display: it reads what a window shows, and does to it what a window manager does."""

    def __init__(self, exe, display):
        self.x = x = xlib.load(exe)
        x.XOpenDisplay.restype, x.XOpenDisplay.argtypes = c_void_p, [c_char_p]
        x.XGetImage.restype = ctypes.POINTER(Image)
        x.XGetImage.argtypes = [c_void_p, c_ulong, c_int, c_int, c_uint, c_uint, c_ulong, c_int]
        x.XDestroyImage.argtypes = [c_void_p]
        x.XCreateWindow.restype = x.XDefaultRootWindow.restype = c_ulong
        self.dpy = x.XOpenDisplay(display.encode())
        if self.dpy:
            self.dpy = c_void_p(self.dpy)

    def sync(self):
        self.x.XSync(self.dpy, 0)

    def read(self, window, w, h):
        """The blue, the green and the red of every pixel, rows from the top."""
        got = self.x.XGetImage(self.dpy, window, 0, 0, w, h, ALL_PLANES, Z_PIXMAP)
        assert got, "the window cannot be read"
        image = got.contents
        assert (image.bits_per_pixel, image.byte_order, image.bytes_per_line) == (32, 0, 4 * w)
        pixels = ctypes.string_at(image.data, 4 * w * h)
        self.x.XDestroyImage(got)
        return colors(pixels)

    def resize(self, window, w, h):
        self.x.XResizeWindow(self.dpy, c_ulong(window), w, h)
        self.sync()

    def cover(self, x, y, w, h):
        """A window over that part of the screen, which no window manager sees."""
        attributes = Attributes(background_pixel=0xABCDEF, override_redirect=1)
        over = self.x.XCreateWindow(self.dpy, c_ulong(self.x.XDefaultRootWindow(self.dpy)), x, y, w, h, 0, 0, 1, None,
                                    c_ulong(OVERRIDE_REDIRECT | 1 << 1), byref(attributes))
        self.x.XMapRaised(self.dpy, c_ulong(over))
        self.sync()
        return over

    def uncover(self, over):
        self.x.XDestroyWindow(self.dpy, c_ulong(over))
        self.sync()

    def place(self, window):
        x, y, child = c_int(), c_int(), c_ulong()
        root = c_ulong(self.x.XDefaultRootWindow(self.dpy))
        self.x.XTranslateCoordinates(self.dpy, c_ulong(window), root, 0, 0, byref(x), byref(y), byref(child))
        return x.value, y.value

    def tell_exposed(self, window, left):
        event = Exposed(type=EXPOSE, window=window, count=left)
        assert self.x.XSendEvent(self.dpy, c_ulong(window), 0, c_long(0), byref(event))
        self.sync()


def colors(pixels):
    return pixels[0::4], pixels[1::4], pixels[2::4]


def painted(rects, w, h):
    """The rectangles over the ground, the later ones on top."""
    row = [bytearray(GROUND.to_bytes(3, "little") + b"\0") * w for _ in range(h)]
    for x, y, wide, high, color in rects:
        x1 = min(x + wide, w)
        if x < x1:
            piece = (color.to_bytes(3, "little") + b"\0") * (x1 - x)
            for line in row[y:y + high]:
                line[4 * x:4 * x1] = piece
    return colors(b"".join(row))


def bands_of(rects, w, h):
    """What is drawn on each band of rows, in order; a rectangle beside the frame is on none."""
    return [[r for r in rects if r[0] < w and r[2] and r[1] < min(top + BAND, h) and r[1] + r[3] > top]
            for top in range(0, h, BAND)]


def runs(flags, h):
    """The rows of the bands that are marked, neighbouring ones together."""
    found = []
    for band, marked in enumerate(flags):
        if marked:
            top, end = band * BAND, min((band + 1) * BAND, h)
            if found and found[-1][1] == top:
                found[-1] = (found[-1][0], end)
            else:
                found.append((top, end))
    return found


class Runner:
    """The program with the window, and what it asks of the server."""

    def __init__(self, exe, display, folder):
        self.tap = Tap(os.path.join(folder, "display"), display)
        self.process = subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                        text=True, env={**os.environ, "DISPLAY": self.tap.path, "LC_ALL": "C"})
        self.first = self.process.stdout.readline().rstrip("\n")

    def ask(self, *numbers):
        self.process.stdin.write(" ".join(map(str, numbers)) + "\n")
        self.process.stdin.flush()
        return self.process.stdout.readline().rstrip("\n")

    def end(self):
        out, err = self.process.communicate("3 0\n", timeout=30)
        self.tap.close()
        return self.process.returncode, out, err


class Window:
    """The window beside the picture it should show."""

    def __init__(self, screen, runner):
        self.screen, self.runner = screen, runner
        found = re.fullmatch(rf"window=(\d+) w={WIDE} h={HIGH}", runner.first)
        assert found, runner.first
        self.id, self.w, self.h, self.bands = int(found[1]), WIDE, HIGH, None
        self.kept = None    # the size of the picture the server has
        self.frames = self.images = 0

    def wrong(self, rects):
        """How many pixels are not those of the picture."""
        now, wanted = self.screen.read(self.id, self.w, self.h), painted(rects, self.w, self.h)
        if now == wanted:
            return 0
        return sum(a != b for a, b in zip(zip(*now), zip(*wanted)))

    def show(self, name, rects, lost=False):
        """A frame of the rectangles: the window has its pixels, only the rows that changed went into the picture
        the server keeps, and the window was filled from it at once: those rows, or all when it lost some."""
        said = self.runner.ask(1, len(rects), *(number for rect in rects for number in rect))
        assert said == f"frame w={self.w} h={self.h} owned=false", (name, said)
        asked = self.runner.tap.taken()
        images = [request for request in asked if isinstance(request, dict) and "put" in request]
        shown = [request for request in asked if isinstance(request, dict) and "copy" in request]
        is_new = self.kept != (self.w, self.h)
        # the first time the graphics context is told that a copy needs no answer
        first, later = [CREATE_PIXMAP, CHANGE_CONTEXT], [FREE_PIXMAP, CREATE_PIXMAP]
        pictures = (later if self.kept else first) if is_new else []
        others = [request for request in asked if not isinstance(request, dict)]
        assert others == [*pictures, GET_SELECTION_OWNER], (name, asked)
        assert all((i["x"], i["w"], i["depth"], i["form"]) == (0, self.w, 24, Z_PIXMAP) for i in images), (name, images)
        assert all(i["bytes"] == 4 * i["w"] * i["h"] for i in images), (name, images)
        rows = []
        for image in images:    # Xlib cuts a large one
            if rows and rows[-1][1] == image["y"]:
                rows[-1] = (rows[-1][0], image["y"] + image["h"])
            else:
                rows.append((image["y"], image["y"] + image["h"]))
        bands = bands_of(rects, self.w, self.h)
        before = [None] * len(bands) if is_new else self.bands
        wanted = runs([a != b for a, b in zip(before, bands)], self.h)
        assert rows == wanted, f"{name}: rows {rows}, not {wanted}"
        filled = [(0, self.h)] if is_new or lost else [(rows[0][0], rows[-1][1])] if rows else []
        assert [(c["y"], c["y"] + c["h"]) for c in shown] == filled, f"{name}: shown {shown}, not {filled}"
        assert all((c["into"], c["x"], c["w"], c["start"]) == (self.id, 0, self.w, (0, c["y"])) for c in shown), shown
        assert len({c["copy"] for c in shown} | {i["put"] for i in images}) <= 1, f"{name}: more than one picture"
        assert not shown or asked.index(shown[0]) > max([n for n, r in enumerate(asked) if r in images], default=-1)
        wrong = self.wrong(rects)
        assert wrong == 0, f"{name}: {wrong} pixels are not those of the picture"
        self.bands, self.kept = bands, (self.w, self.h)
        self.frames, self.images = self.frames + 1, self.images + len(images)

    def news(self, wanted, seconds=10):
        """Takes events until the program knows the size and, when asked, that something was lost."""
        exposed, end = 0, time.monotonic() + seconds
        while time.monotonic() < end:
            said = re.fullmatch(r"events=(\d+) exposed=(\d+) w=(\d+) h=(\d+)", self.runner.ask(2, 50))
            exposed += int(said[2])
            if (int(said[3]), int(said[4])) == (self.w, self.h) and (exposed or not wanted):
                self.runner.ask(2, 0)
                self.runner.tap.taken()
                return exposed
        raise AssertionError(f"the program was told of {said[0]}, not of {self.w} x {self.h}")


BASE = [(0, 0, 60, HIGH, 0x202020), (100, 34, 300, 10, 0xFF0000), (100, 400, 50, 50, 0x00FF00),
        (1000, 700, 100, 20, 0x0000FF)]


def check_rows(window):
    """Which rows go to the window."""
    window.news(False)
    window.show("first", BASE)
    window.show("same", BASE)
    window.show("one_band", [*BASE, (100, 35, 10, 5, 0x123456)])
    window.show("one_row", [*BASE, (0, 100, WIDE, 1, 0xFFFFFF)])
    window.show("row_moved_in_its_band", [*BASE, (0, 101, WIDE, 1, 0xFFFFFF)])
    window.show("last_row", [*BASE, (0, HIGH - 1, WIDE, 1, 0xFFFFFF)])
    window.show("first_and_last_pixel", [*BASE, (0, 0, 1, 1, 0xFFFFFF), (WIDE - 1, HIGH - 1, 1, 1, 0xFFFFFE)])
    window.show("band_edges", [*BASE, (5, 47, 9, 2, 0xFFFFFF)])
    window.show("every_other_band", [*BASE, *((200, top, 7, 3, 0xF0F0F0) for top in range(3, HIGH, 2 * BAND))])
    window.show("beside_the_window", [*BASE, (WIDE, 0, 10, HIGH, 0xFFFFFF), (0, HIGH, WIDE, 10, 0xFFFFFF)])
    window.show("nothing_but_ground", [])
    window.show("again_nothing", [])


def by_chance(chance, w, h):
    return (chance.randrange(w + 20), chance.randrange(h + 20), chance.randrange(1, 200), chance.randrange(1, 60),
            chance.randrange(1 << 24))


def check_chance(window, frames):
    """Most rectangles stay from one frame to the next."""
    chance = random.Random(24)
    rects = [by_chance(chance, window.w, window.h) for _ in range(12)]
    for n in range(frames):
        for _ in range(chance.randrange(3)):
            rects[chance.randrange(len(rects))] = by_chance(chance, window.w, window.h)
        window.show(f"chance_{n}", rects)


def check_lost(window):
    """What the server threw away comes back whole, once."""
    screen, rects = window.screen, [*BASE, (300, 300, 400, 200, 0x804020)]
    window.show("before_lost", rects)
    x, y = screen.place(window.id)
    for name, parts in (("covered", [(350, 330, 100, 100)]), ("covered_twice", [(10, 10, 50, 700), (400, 5, 600, 20)])):
        over = [screen.cover(x + a, y + b, w, h) for a, b, w, h in parts]
        for one in over:
            screen.uncover(one)
        assert window.news(True) >= 1, name
        window.show(name, rects, lost=True)
        window.show(name + "_again", rects)
    # a part of several, of which more are to come
    screen.tell_exposed(window.id, 3)
    window.news(False)
    window.show("first_of_several", rects, lost=True)
    screen.tell_exposed(window.id, 0)
    assert window.news(True) == 1
    window.show("told_of_nothing_lost", [], lost=True)
    # gone from the screen and back
    screen.x.XUnmapWindow(screen.dpy, c_ulong(window.id))
    screen.sync()
    window.news(False)
    screen.x.XMapWindow(screen.dpy, c_ulong(window.id))
    screen.sync()
    assert window.news(True) >= 1
    window.show("mapped_again", rects, lost=True)


def check_sizes(window):
    """The window grows and shrinks: the frame has its size and goes to it whole."""
    # the server reads only what is on the screen
    window.screen.x.XMoveWindow(window.screen.dpy, c_ulong(window.id), 0, 0)
    window.screen.sync()
    window.news(False)
    window.show("before_sizes", BASE)
    for w, h in ((1300, 900), (1301, 901), (700, 450), (333, 17), (40, 1), (1, 40), (1, 1), (1500, 950), (WIDE, HIGH)):
        before = window.w, window.h
        shown = window.screen.read(window.id, *before)
        window.screen.resize(window.id, w, h)
        window.w, window.h = w, h
        # until a frame of the new size comes nothing else is painted: no flash of a background
        kept = kept_rows(window.screen.read(window.id, w, h), shown, (w, h), before)
        assert kept, f"{before} -> {(w, h)}: the server painted over the window"
        window.news(False)
        window.show(f"size_{w}_{h}", BASE)
        window.show(f"size_{w}_{h}_again", BASE)
    # two sizes of which the program sees the last one only
    window.screen.resize(window.id, 800, 600)
    window.screen.resize(window.id, WIDE, HIGH)
    window.news(False)
    window.show("size_back", BASE, lost=True)


def kept_rows(now, before, size, old):
    """Whether the part both sizes have shows what it did."""
    w, h = min(size[0], old[0]), min(size[1], old[1])
    return all(now[c][y * size[0]:y * size[0] + w] == before[c][y * old[0]:y * old[0] + w]
               for c in range(3) for y in range(h))


class OtherServer:
    """An X server without a screen, for one kind of visual."""

    def __init__(self, program, depth):
        there, ours = os.pipe()
        self.process = subprocess.Popen([program, "-displayfd", str(ours), "-screen", "0", f"1280x800x{depth}"],
                                        pass_fds=(ours,), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        os.close(ours)
        with os.fdopen(there) as told:
            self.display = f":{told.readline().strip()}"

    def stop(self, how=signal.SIGTERM):
        if self.process.poll() is None:
            self.process.send_signal(how)
        self.process.wait(timeout=20)


def check_other_visuals(exe, program):
    """A server whose default visual does not fit: the program says why and opens nothing."""
    for depth, reason in ((16, "visual_depth_not_24_or_32 depth=16"), (30, "visual_depth_not_24_or_32 depth=30"),
                          (8, "visual_not_true_color depth=8")):
        server = OtherServer(program, depth)
        try:
            run = subprocess.run([exe], input="3 0\n", capture_output=True, text=True, timeout=30,
                                 env={**os.environ, "DISPLAY": server.display})
        finally:
            server.stop()
        said = run.stdout.splitlines()
        assert run.returncode == 0 and run.stderr == "", (depth, run)
        assert said[0].startswith(f"event=platform_open status=rejected reason={reason} "), (depth, said)
        assert said[1:] == ["window=none", "live=0"], (depth, said)
        print(f"event=other_visual depth={depth} status=refused")


def check_gone(exe, program, folder):
    """The server ends under the program: Xlib ends it as well, at the next frame."""
    server = OtherServer(program, 24)
    screen = Screen(exe, server.display)
    try:
        runner = Runner(exe, server.display, folder)
        window = Window(screen, runner)
        check_rows(window)
        server.stop(signal.SIGKILL)
        assert runner.ask(1, 0) == "", "a frame was shown on a display that is gone"
        code, out, err = runner.process.wait(timeout=20), runner.process.stdout.read(), runner.process.stderr.read()
        assert code == 1 and out == "" and "broken" in err, (code, out, err)
    finally:
        server.stop(signal.SIGKILL)
    print("event=server_gone status=ok")


def main():
    exe, display = sys.argv[1], os.environ.get("DISPLAY", "")
    if display.split(".")[0] in ("", ":0"):
        print("SKIP: no display, or the one of the desktop")
        return 77
    screen = Screen(exe, display)
    if not screen.dpy:
        print("SKIP: the display does not open")
        return 77
    with tempfile.TemporaryDirectory() as folder:
        runner = Runner(exe, display, folder)
        window = Window(screen, runner)
        check_rows(window)
        check_chance(window, 60)
        check_lost(window)
        check_sizes(window)
        assert runner.end() == (0, "live=0\n", ""), "the end"
        print(f"event=cpu_window frames={window.frames} images={window.images} status=ok")
        program = shutil.which("Xvfb")
        if program:
            check_other_visuals(exe, program)
            check_gone(exe, program, folder)
        else:
            print("event=other_visual status=skipped reason=no_xvfb")
    return 0


if __name__ == "__main__":
    sys.exit(main())
