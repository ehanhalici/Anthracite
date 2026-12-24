"""The processor's drawing against OpenGL's: the same scenes (draw_scenes.hats), pixel by pixel. Both programs write
their frames to files, OpenGL's as it reads them back from what the card drew into.

usage: verify_cpu_drawing.py [--card <weston, or nothing>] <gl_scenes> <cpu_scenes> <generated tables> <source tables>
                             [kept directory]

Without --card the window of gl_scenes opens on the X11 display of the environment. With it gl_scenes is built for
Wayland and its window opens in a Weston without a screen, so the graphics card draws; which one is the choice of the
EGL of the environment (__EGL_VENDOR_LIBRARY_FILENAMES), and its name is told.

Each scene says how far a channel may be from OpenGL's. A pixel farther than that is an error, and its
place and both colours are told; a scene without a limit is only told. 77 when there is no display, no Weston, or no
card it draws with.
"""
import collections
import ctypes
import os
import re
import subprocess
import sys
import tempfile
import time
from ctypes import c_char_p, c_int, c_ulong, c_void_p

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "win_wl"))
import xlib  # noqa: E402  (tests/support/xlib.py)
from in_weston import CARD, SOCKET, running  # noqa: E402  (tests/win_wl/in_weston.py)

Z_PIXMAP, ALL_PLANES = 2, 0xFFFFFFFF
TOLD = 6                # how many of the worst pixels are told
ABSENT = 77
WIDTH, HEIGHT = 1100, 720       # as large as the window of the program opens
# How many pixels of a scene may be beyond its limit on a card with that in its name: as many as were measured, and none
# on any other. In "flat" the centres of these pixels lie on the edge of a quad (150.5 from the top), which this card
# gives to the other side.
ON_AN_EDGE = {("flat", "radeonsi"): 163}


class Image(ctypes.Structure):      # the head of an XImage
    _fields_ = [("width", c_int), ("height", c_int), ("xoffset", c_int), ("format", c_int), ("data", c_void_p),
                ("byte_order", c_int), ("bitmap_unit", c_int), ("bitmap_bit_order", c_int), ("bitmap_pad", c_int),
                ("depth", c_int), ("bytes_per_line", c_int), ("bits_per_pixel", c_int)]


class Screen:
    """This side of the display: it reads what a window shows (tests/gfx_dx/verify_dx_drawing.py)."""

    def __init__(self, exe):
        self.x = xlib.load(exe)
        self.x.XOpenDisplay.restype = c_void_p
        self.x.XOpenDisplay.argtypes = [c_char_p]
        self.x.XGetImage.restype = ctypes.POINTER(Image)
        self.x.XGetImage.argtypes = [c_void_p, c_ulong, c_int, c_int, ctypes.c_uint, ctypes.c_uint, c_ulong, c_int]
        self.x.XDestroyImage.argtypes = [c_void_p]
        self.dpy = self.x.XOpenDisplay(None)

    def read(self, window, w, h):
        """b, g, r and an unused byte for every pixel, rows from the top."""
        got = self.x.XGetImage(self.dpy, window, 0, 0, w, h, ALL_PLANES, Z_PIXMAP)
        assert got, "the window cannot be read"
        image = got.contents
        assert image.bits_per_pixel == 32 and image.byte_order == 0 and image.bytes_per_line == 4 * w
        pixels = ctypes.string_at(image.data, 4 * w * h)
        self.x.XDestroyImage(got)
        return pixels

    def settled(self, window, w, h):
        """The window once two readings in a row are the same: a swap reaches it a moment later."""
        last = self.read(window, w, h)
        for _ in range(100):
            time.sleep(0.05)
            now = self.read(window, w, h)
            if now == last:
                return now
            last = now
        raise AssertionError("the window never settles")


def apart(ours, theirs, w, h):
    """How many pixels are how far apart, and the places, the farthest first."""
    counts, places = collections.Counter(), []
    for y in range(h):
        a, b = ours[4 * w * y:4 * w * (y + 1)], theirs[4 * w * y:4 * w * (y + 1)]
        if a == b:
            continue
        for x in range(w):
            p, q = a[4 * x:4 * x + 3], b[4 * x:4 * x + 3]
            if p != q:
                far = max(abs(i - j) for i, j in zip(p, q))
                counts[far] += 1
                places.append((far, x, y, p[::-1].hex(), q[::-1].hex()))
    places.sort(key=lambda place: (-place[0], place[2], place[1]))
    return counts, places


def compare(name, limit, card, ours, theirs, w, h):
    """How many pixels are farther apart than the scene allows, without those the card may have on an edge."""
    counts, places = apart(ours, theirs, w, h)
    allowed = 255 if limit == "none" else int(limit)
    beyond = sum(n for far, n in counts.items() if far > allowed)
    on_an_edge = max((n for (scene, part), n in ON_AN_EDGE.items() if scene == name and part in card), default=0)
    spread = "".join(f" by_{far}={counts[far]}" for far in sorted(counts)[:4]) + f" farthest={max(counts, default=0)}"
    print(f"event=scene_compared scene={name} limit={limit} pixels={w * h} beyond={beyond} on_an_edge={on_an_edge}"
          f"{spread}")
    if beyond <= on_an_edge:
        return 0
    for far, x, y, p, q in places[:TOLD]:
        if far > allowed:
            print(f"  x={x} y={y} processor={p} opengl={q}")
    return beyond


def read_file(path):
    with open(path, "rb") as file:
        return file.read()


def said_by(command, environment):
    done = subprocess.run(command, env=environment, stdout=subprocess.PIPE, text=True, timeout=120)
    assert done.returncode == 0, ("the program failed", command[0], done.returncode, done.stdout[-600:])
    assert "engine=true" in done.stdout and "status=failed" not in done.stdout, done.stdout
    return done.stdout


def drawn_on_display(command):
    """What gl_scenes says on the X11 display; nothing when there is none."""
    if not os.environ.get("DISPLAY") or not Screen(command[0]).dpy:
        print("event=cpu_drawing status=skipped reason=no_display")
        return None
    return said_by(command, os.environ)


def drawn_on_card(weston, command):
    """What gl_scenes says in a Weston that draws with the card; nothing when there is none."""
    if not weston or not os.path.exists(weston):
        print("event=cpu_drawing status=skipped reason=no_weston")
        return None
    began = False
    try:
        with running(weston, WIDTH, HEIGHT, display=CARD) as (_, directory):
            began = True
            environment = {k: v for k, v in os.environ.items() if k != "DISPLAY"}
            return said_by(command, {**environment, "XDG_RUNTIME_DIR": directory, "WAYLAND_DISPLAY": SOCKET})
    except AssertionError:
        if began:
            raise
        print("event=cpu_drawing status=skipped reason=weston_without_a_card")
        return None


def main():
    given = sys.argv[1:]
    on_card = given[0] == "--card"
    weston, given = (given[1], given[2:]) if on_card else (None, given)
    gl_scenes, cpu_scenes, *tables = given[:4]
    with tempfile.TemporaryDirectory() as own:
        directory = given[4] if len(given) > 4 else own
        command = [gl_scenes, directory, *tables]
        said = drawn_on_card(weston, command) if on_card else drawn_on_display(command)
        if said is None:
            return ABSENT
        w, h = map(int, re.search(r"^window=open w=(\d+) h=(\d+)$", said, re.M).groups())
        card = re.search(r"^card=(.*)$", said, re.M)[1]
        print(f"event=cpu_drawing_card name={card!r}")
        drawn = said_by([cpu_scenes, str(w), str(h), directory, *tables], os.environ)
        assert drawn.rstrip().endswith("kept=0"), drawn
        scenes = re.findall(r"^scene=(\w+) limit=(\d|none)$", said, re.M)
        assert scenes == re.findall(r"^scene=(\w+) limit=(\d|none)$", drawn, re.M), (said, drawn)
        beyond = 0
        for name, limit in scenes:
            theirs, ours = (read_file(os.path.join(directory, file)) for file in (name + ".gl", name))
            assert len(ours) == len(theirs) == 4 * w * h, f"{name}: {len(ours)} and {len(theirs)} bytes"
            beyond += compare(name, limit, card, ours, theirs, w, h)
    print(f"event=cpu_drawing scenes={len(scenes)} beyond={beyond}")
    return 1 if beyond or not scenes else 0


if __name__ == "__main__":
    sys.exit(main())
