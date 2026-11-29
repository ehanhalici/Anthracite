#!/usr/bin/env python3
"""Paced wheel and scrollbar-drag input through XTEST. Never sends keys.

Usage:
  xt_input.py wheel --window ID [--seconds 20] [--rate 20] [--sweep 40]
  xt_input.py drag  --window ID [--seconds 20] [--period 2.0] [--from-right 5]
  add --probe to only check that the input scrolls the window (then undoes it)

The pointer is placed inside window ID (as xdotool prints it), by default over
the middle of the document. The document is first scrolled to the top; a drag then
grabs the scrollbar thumb, found as the pixels of its column that change when the
document scrolls. The line {"status": "ready"} is printed when the timed input
starts. The run stops with exit code 3 as soon as the pointer
is not where this program left it (somebody moved the mouse) or another window is
under it; a held button is always released. Needs libXtst/libX11 and xdotool (found in /nix/store).
"""
import argparse
import ctypes
import glob
import hashlib
import json
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proc_cpu  # noqa: E402

ABORTED = 3
NOT_SCROLLING = 4
Z_PIXMAP = 2
WHEEL_UP, WHEEL_DOWN, LEFT = 4, 5, 1


def load(pattern, name):
    for path in [name] + sorted(glob.glob(pattern), reverse=True):
        try:
            return ctypes.CDLL(path)
        except OSError:
            continue
    raise SystemExit(f"cannot load {name}")


class XImage(ctypes.Structure):
    """Leading fields of Xlib's XImage, up to the row size."""
    _fields_ = [("width", ctypes.c_int), ("height", ctypes.c_int), ("xoffset", ctypes.c_int),
                ("format", ctypes.c_int), ("data", ctypes.c_void_p), ("byte_order", ctypes.c_int),
                ("bitmap_unit", ctypes.c_int), ("bitmap_bit_order", ctypes.c_int),
                ("bitmap_pad", ctypes.c_int), ("depth", ctypes.c_int), ("bytes_per_line", ctypes.c_int)]


class Server:
    def __init__(self):
        self.x = load("/nix/store/*-libx11-*/lib/libX11.so.6", "libX11.so.6")
        self.xt = load("/nix/store/*libxtst-*/lib/libXtst.so.6", "libXtst.so.6")
        self.x.XOpenDisplay.restype = ctypes.c_void_p
        self.x.XOpenDisplay.argtypes = [ctypes.c_char_p]
        self.x.XDefaultRootWindow.restype = ctypes.c_ulong
        self.x.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
        self.x.XQueryPointer.argtypes = [ctypes.c_void_p, ctypes.c_ulong] + [ctypes.c_void_p] * 7
        self.x.XFlush.argtypes = [ctypes.c_void_p]
        self.x.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
        self.x.XGetImage.restype = ctypes.POINTER(XImage)
        self.x.XGetImage.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_int,
                                     ctypes.c_uint, ctypes.c_uint, ctypes.c_ulong, ctypes.c_int]
        self.x.XFree.argtypes = [ctypes.c_void_p]
        self.xt.XTestFakeButtonEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]
        self.xt.XTestFakeMotionEvent.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int,
                                                 ctypes.c_int, ctypes.c_ulong]
        self.display = self.x.XOpenDisplay(None)
        if not self.display:
            raise SystemExit(f"cannot open display {os.environ.get('DISPLAY')}")
        self.root = self.x.XDefaultRootWindow(self.display)
        self.expected = None

    def pointer(self):
        root, child = ctypes.c_ulong(), ctypes.c_ulong()
        rx, ry, wx, wy = (ctypes.c_int() for _ in range(4))
        mask = ctypes.c_uint()
        self.x.XQueryPointer(self.display, self.root, ctypes.byref(root), ctypes.byref(child),
                             ctypes.byref(rx), ctypes.byref(ry), ctypes.byref(wx), ctypes.byref(wy),
                             ctypes.byref(mask))
        return rx.value, ry.value

    def move(self, x, y):
        self.xt.XTestFakeMotionEvent(self.display, -1, x, y, 0)
        self.x.XSync(self.display, 0)
        self.expected = (x, y)

    def button(self, number, press):
        self.xt.XTestFakeButtonEvent(self.display, number, 1 if press else 0, 0)
        self.x.XFlush(self.display)

    def screen_digest(self, x, y, width, height):
        """Digest of a screen rectangle; the pixels are never stored."""
        image = self.x.XGetImage(self.display, self.root, x, y, width, height,
                                 ctypes.c_ulong(-1).value, Z_PIXMAP)
        if not image:
            raise SystemExit("cannot read the screen rectangle of the window")
        data = image.contents.data
        digest = hashlib.sha256(ctypes.string_at(data, image.contents.bytes_per_line * height)).hexdigest()
        self.x.XFree(data)
        self.x.XFree(image)
        return digest

    def screen_column(self, x, y, height):
        """The pixels of a one pixel wide screen column (kept in memory only)."""
        image = self.x.XGetImage(self.display, self.root, x, y, 1, height, ctypes.c_ulong(-1).value, Z_PIXMAP)
        if not image:
            raise SystemExit("cannot read the scrollbar column")
        stride, data = image.contents.bytes_per_line, image.contents.data
        raw = ctypes.string_at(data, stride * height)
        self.x.XFree(data)
        self.x.XFree(image)
        return [raw[row * stride:row * stride + 4] for row in range(height)]

    def notches(self, number, count, gap):
        for _ in range(count):
            self.button(number, True)
            self.button(number, False)
            time.sleep(gap)

    def left_held(self):
        root, child = ctypes.c_ulong(), ctypes.c_ulong()
        rx, ry, wx, wy = (ctypes.c_int() for _ in range(4))
        mask = ctypes.c_uint()
        self.x.XQueryPointer(self.display, self.root, ctypes.byref(root), ctypes.byref(child),
                             ctypes.byref(rx), ctypes.byref(ry), ctypes.byref(wx), ctypes.byref(wy),
                             ctypes.byref(mask))
        return bool(mask.value & (1 << 8))  # Button1Mask

    def undisturbed(self):
        x, y = self.pointer()
        return abs(x - self.expected[0]) <= 2 and abs(y - self.expected[1]) <= 2


def xdotool(*args):
    if not proc_cpu.xdotool_path():
        raise SystemExit("xdotool not found")
    return proc_cpu.xdotool(*args)


def target_box(window):
    box = proc_cpu.window_box(window)
    if not box:
        raise SystemExit(f"window {window} does not exist")
    return (window, *box)


def window_under_pointer():
    shell = dict(line.split("=", 1) for line in xdotool("getmouselocation", "--shell").splitlines() if "=" in line)
    return shell.get("WINDOW")


def window_under_pointer_is(window):
    return window_under_pointer() == window


def paced(seconds, rate):
    """Yields (index, elapsed) on an absolute schedule; late ticks are not repeated."""
    start = time.monotonic()
    index = 0
    while True:
        due = index / rate
        if due >= seconds:
            return
        wait = start + due - time.monotonic()
        if wait > 0:
            time.sleep(wait)
        yield index, time.monotonic() - start
        index += 1


def wheel(server, args):
    sent = 0
    for index, _ in paced(args.seconds, args.rate):
        if not server.undisturbed():
            return ABORTED, {"notches": sent, "reason": "pointer moved"}
        number = WHEEL_DOWN if (index // args.sweep) % 2 == 0 else WHEEL_UP
        server.button(number, True)
        server.button(number, False)
        sent += 1
    return 0, {"notches": sent, "rate": args.rate, "sweep": args.sweep}


def go_home(server, args, box):
    """Pointer over the document, document at its top."""
    _, wx, wy, width, height = box
    server.move(wx + round(width * args.x_fraction), wy + height // 2)
    server.notches(WHEEL_UP, 200, 0.004)
    time.sleep(0.8)


def find_thumb(server, args, box):
    """Screen y inside the scrollbar thumb while the document is at its top."""
    _, wx, wy, width, height = box
    column = wx + width - max(args.from_right - 2, 2)
    top, rows = wy + height // 33, height * 89 // 100
    at_top = server.screen_column(column, top, rows)
    server.notches(WHEEL_DOWN, 12, 0.03)
    time.sleep(0.8)
    lower = server.screen_column(column, top, rows)
    go_home(server, args, box)
    changed = [row for row in range(rows) if at_top[row] != lower[row]]
    if not changed:
        raise SystemExit("no scrollbar thumb found in the column")
    return top + changed[0] + 10


def drag(server, args, x, top, bottom):
    server.move(x, top)
    server.button(LEFT, True)
    moves = 0
    try:
        for _, elapsed in paced(args.seconds, args.motion_rate):
            if not server.undisturbed():
                return ABORTED, {"moves": moves, "reason": "pointer moved"}
            phase = (elapsed / args.period) % 1.0
            fraction = 2 * phase if phase < 0.5 else 2 - 2 * phase
            server.move(x, round(top + (bottom - top) * fraction))
            moves += 1
    finally:
        server.button(LEFT, False)
    return 0, {"moves": moves, "period": args.period, "motion_rate": args.motion_rate}


def probe(server, args, box, x, top, bottom):
    """The input must change what the window shows."""
    _, wx, wy, width, height = box
    # The left 90% only: a scrollbar thumb or hover effect alone does not count.
    area = (wx, wy, width * 9 // 10, height)
    before = server.screen_digest(*area)
    if args.kind == "wheel":
        server.notches(WHEEL_DOWN, 5, 0.05)
        time.sleep(0.6)
        after = server.screen_digest(*area)
    else:
        server.move(x, top)
        server.button(LEFT, True)
        try:
            for step in range(1, 11):
                server.move(x, top + (bottom - top) * step // 10)
                time.sleep(0.03)
            time.sleep(0.6)
            after = server.screen_digest(*area)
        finally:
            server.button(LEFT, False)
    return before != after


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("kind", choices=("wheel", "drag"))
    parser.add_argument("--window", required=True)
    parser.add_argument("--seconds", type=float, default=20.0)
    parser.add_argument("--rate", type=float, default=20.0, help="wheel notches per second")
    parser.add_argument("--sweep", type=int, default=40, help="notches before reversing")
    parser.add_argument("--period", type=float, default=2.0, help="drag: seconds per down-and-up")
    parser.add_argument("--motion-rate", type=float, default=125.0)
    parser.add_argument("--from-right", type=int, default=5, help="drag: scrollbar x from the right edge")
    parser.add_argument("--travel", type=float, default=0.6, help="drag: thumb travel, fraction of height")
    parser.add_argument("--x-fraction", type=float, default=0.6, help="wheel: pointer x")
    parser.add_argument("--probe", action="store_true")
    args = parser.parse_args()

    box = target_box(args.window)
    window, wx, wy, width, height = box
    xdotool("windowactivate", "--sync", window)
    xdotool("windowraise", window)
    server = Server()
    server.move(wx + round(width * args.x_fraction), wy + height // 2)
    time.sleep(0.3)
    if not server.undisturbed() or not window_under_pointer_is(window):
        print(json.dumps({"status": "aborted", "reason": "target window is not under the pointer",
                          "expected": args.window, "found": window_under_pointer(),
                          "pointer": server.pointer(), "wanted": server.expected, "box": box[1:]}))
        return ABORTED
    go_home(server, args, box)
    x = top = bottom = 0
    if args.kind == "drag":
        x = wx + width - args.from_right
        top = find_thumb(server, args, box)
        bottom = min(top + round(height * args.travel), wy + height - 40)
    else:
        x, top = wx + round(width * args.x_fraction), wy + height // 2
    if args.probe:
        moved = probe(server, args, box, x, top, bottom)
        go_home(server, args, box)
        print(json.dumps({"status": "ok" if moved else "no-scroll", "kind": args.kind,
                          "window": [width, height]}))
        return 0 if moved else NOT_SCROLLING
    server.move(x, top)
    time.sleep(0.2)
    print(json.dumps({"status": "ready"}), flush=True)
    if args.kind == "wheel":
        code, detail = wheel(server, args)
    else:
        code, detail = drag(server, args, x, top, bottom)
    if code == 0 and not window_under_pointer_is(window):
        code, detail = ABORTED, {**detail, "reason": "window under the pointer changed"}
    status = "ok" if code == 0 else "aborted"
    print(json.dumps({"status": status, "kind": args.kind, "window": [width, height], **detail}))
    return code


if __name__ == "__main__":
    sys.exit(main())
