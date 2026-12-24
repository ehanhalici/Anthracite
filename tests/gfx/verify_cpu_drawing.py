"""The processor's drawing against OpenGL's: the same scenes (draw_scenes.hats), pixel by pixel. The window
of gl_scenes is read from the X server, the files of cpu_scenes from a directory of their own.

usage: verify_cpu_drawing.py <gl_scenes> <cpu_scenes> <generated tables> <source tables> [kept directory]

Each scene says how far a channel may be from OpenGL's. A pixel farther than that is an error, and its
place and both colours are told; a scene without a limit is only told. 77 when there is no display.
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

Z_PIXMAP, ALL_PLANES = 2, 0xFFFFFFFF
TOLD = 6                # how many of the worst pixels are told


class Image(ctypes.Structure):      # the head of an XImage
    _fields_ = [("width", c_int), ("height", c_int), ("xoffset", c_int), ("format", c_int), ("data", c_void_p),
                ("byte_order", c_int), ("bitmap_unit", c_int), ("bitmap_bit_order", c_int), ("bitmap_pad", c_int),
                ("depth", c_int), ("bytes_per_line", c_int), ("bits_per_pixel", c_int)]


class Screen:
    """This side of the display: it reads what a window shows."""

    def __init__(self, exe):
        listed = subprocess.run(["ldd", exe], capture_output=True, text=True, check=True).stdout
        self.x = ctypes.CDLL(re.search(r"libX11\.so\.6 => (\S+)", listed).group(1))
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


def compare(name, limit, ours, theirs, w, h):
    counts, places = apart(ours, theirs, w, h)
    allowed = 255 if limit == "none" else int(limit)
    beyond = sum(n for far, n in counts.items() if far > allowed)
    spread = "".join(f" by_{far}={counts[far]}" for far in sorted(counts)[:4]) + f" farthest={max(counts, default=0)}"
    print(f"event=scene_compared scene={name} limit={limit} pixels={w * h} beyond={beyond}{spread}")
    for far, x, y, p, q in places[:TOLD]:
        if far > allowed:
            print(f"  x={x} y={y} processor={p} opengl={q}")
    return beyond


def main():
    gl_scenes, cpu_scenes, generated, source = sys.argv[1:5]
    if not os.environ.get("DISPLAY"):
        print("no display")
        return 77
    screen = Screen(gl_scenes)
    if not screen.dpy:
        print("the display does not open")
        return 77
    shown = subprocess.Popen([gl_scenes, generated, source], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    beyond = scenes = 0
    try:
        size = None
        while size is None:
            line = shown.stdout.readline()
            assert line and not line.startswith("window=none"), "no window"
            size = re.match(r"window=(\d+) w=(\d+) h=(\d+)", line)
        window, w, h = map(int, size.groups())
        with tempfile.TemporaryDirectory() as own:
            directory = sys.argv[5] if len(sys.argv) > 5 else own
            drawn = subprocess.run([cpu_scenes, str(w), str(h), directory, generated, source], capture_output=True,
                                   text=True, check=True).stdout
            assert "engine=true" in drawn and "failed" not in drawn and drawn.rstrip().endswith("kept=0"), drawn
            for line in shown.stdout:
                scene = re.match(r"scene=(\w+) limit=(\d|none)", line)
                if not scene:
                    assert "engine=false" not in line, line
                    continue
                name, limit = scene[1], scene[2]
                theirs = screen.settled(window, w, h)
                with open(os.path.join(directory, name), "rb") as file:
                    ours = file.read()
                assert len(ours) == 4 * w * h, f"{name}: {len(ours)} bytes"
                if len(sys.argv) > 5:
                    with open(os.path.join(directory, name + ".gl"), "wb") as file:
                        file.write(theirs)
                beyond += compare(name, limit, ours, theirs, w, h)
                scenes += 1
                shown.stdin.write("1\n")
                shown.stdin.flush()
        assert shown.wait(timeout=20) == 0, "the program with the window failed"
    finally:
        if shown.poll() is None:
            shown.kill()
            shown.wait()
    print(f"event=cpu_drawing scenes={scenes} beyond={beyond}")
    return 1 if beyond or scenes == 0 else 0


if __name__ == "__main__":
    sys.exit(main())
