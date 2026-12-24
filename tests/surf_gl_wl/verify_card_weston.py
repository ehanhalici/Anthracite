"""Frames drawn with OpenGL in a Wayland window (src/surf_gl_wl), in Weston: a compositor that others wrote, which
draws with the card itself and says how its pixels may lie. It has no screen (its headless output), so no display is
needed; what it shows is read from its own screenshots, and has to be the picture, pixel by pixel.

usage: verify_card_weston.py <card_window_contracts> <weston, or nothing>

77: there is no Weston, or it does not draw with a card (Weston's software renderer takes no buffers of one, which the
program tells by name and does not open).
"""
import os
import pathlib
import random
import re
import struct
import subprocess
import sys
import tempfile
import time
import zlib

TESTS = pathlib.Path(__file__).resolve().parents[1]
sys.path[:0] = [str(TESTS / "win_wl"), str(TESTS / "surf_cpu_x11")]
from verify_cpu_window import painted  # noqa: E402
from verify_wayland_window import Program  # noqa: E402

FRAME, NEWS = 1, 2
WIDTH, HEIGHT = 1100, 720
ABSENT = 77


def png_colors(path):
    """The blue, the green and the red of every pixel of a picture as Weston writes them, rows from the top."""
    data, at, packed = path.read_bytes(), 8, b""
    while at < len(data):
        size, kind = struct.unpack_from(">I4s", data, at)
        body = data[at + 8:at + 8 + size]
        if kind == b"IHDR":
            width, height, depth, color, _, _, lace = struct.unpack(">IIBBBBB", body)
            assert (depth, lace) == (8, 0) and color in (2, 6), (depth, color, lace)
        elif kind == b"IDAT":
            packed += body
        at += size + 12
    step = 3 if color == 2 else 4
    rows, before = zlib.decompress(packed), bytes(width * step)
    out = bytearray()
    for y in range(height):
        start = y * (width * step + 1)
        way, row = rows[start], bytearray(rows[start + 1:start + 1 + width * step])
        for i in range(len(row)) if way else ():
            left = row[i - step] if i >= step else 0
            up, corner = before[i], before[i - step] if i >= step else 0
            if way == 1:
                row[i] = row[i] + left & 255
            elif way == 2:
                row[i] = row[i] + up & 255
            elif way == 3:
                row[i] = row[i] + (left + up) // 2 & 255
            else:
                near = left + up - corner
                far = abs(near - left), abs(near - up), abs(near - corner)
                row[i] = row[i] + (left if far[0] <= min(far[1:]) else up if far[1] <= far[2] else corner) & 255
        before = row
        out += row
    return width, height, (bytes(out[2::step]), bytes(out[1::step]), bytes(out[0::step]))


def png_halves(path, upper, lower):
    """A picture of the window's size, its upper half of one colour and its lower half of the other."""
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    rows = b"".join(b"\0" + (upper if y < HEIGHT // 2 else lower).to_bytes(3, "big") * WIDTH for y in range(HEIGHT))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 2, 0, 0, 0)) +
                     chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


class Weston:
    """The compositor, ended with its own process."""

    def __init__(self, weston, directory):
        self.upside_down = False
        self.weston, self.directory, self.log = weston, directory, os.path.join(directory, "log")
        environment = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY")}
        self.environment = {**environment, "XDG_RUNTIME_DIR": directory}
        with open(self.log, "wb") as log:
            self.process = subprocess.Popen(
                [weston, "--no-config", "--backend=headless", "--shell=kiosk", "--renderer=gl", "--socket=in-weston",
                 "--idle-time=0", "--debug", f"--width={WIDTH}", f"--height={HEIGHT}"],
                env=self.environment, stdout=log, stderr=log)
        end = time.monotonic() + 15
        # its socket is there before all that is behind it: a first picture can be taken when it is
        while self.process.poll() is None and not self.photograph():
            assert time.monotonic() < end, ("Weston does not begin", self.said()[-600:])
            time.sleep(0.05)

    def said(self):
        return pathlib.Path(self.log).read_text(errors="replace")

    def photograph(self):
        """The file of what it shows now, or nothing."""
        for old in pathlib.Path(self.directory).glob("*.png"):
            old.unlink()
        shooter = os.path.join(os.path.dirname(self.weston), "weston-screenshooter")
        done = subprocess.run([shooter], cwd=self.directory, env={**self.environment, "WAYLAND_DISPLAY": "in-weston"},
                              capture_output=True, text=True, timeout=30)
        self.last = done.returncode, done.stderr[-200:], self.process.poll()
        taken = list(pathlib.Path(self.directory).glob("*.png"))
        return taken[0] if done.returncode == 0 and len(taken) == 1 else None

    def picture(self):
        """What it shows now."""
        taken = self.photograph()
        assert taken, ("no picture of Weston", *self.last, self.said()[-600:])
        width, height, colors = png_colors(taken)
        assert (width, height) == (WIDTH, HEIGHT), (width, height)
        if self.upside_down:
            colors = tuple(b"".join(channel[y * width:(y + 1) * width] for y in reversed(range(height)))
                           for channel in colors)
        return colors

    def is_upside_down(self):
        """Without a screen and with NVIDIA's driver Weston photographs everything upside down (15.0.1 with
        615.78.08): what a program of its own shows, which draws nothing with the card, says whether it does."""
        path = pathlib.Path(self.directory, "halves")
        png_halves(path, 0xAA0000, 0x00AA00)
        client = subprocess.Popen([os.path.join(os.path.dirname(self.weston), "weston-image"), str(path)],
                                  env={**self.environment, "WAYLAND_DISPLAY": "in-weston"}, stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL)
        upper, lower, end = (0, 0, 0xAA), (0, 0xAA, 0), time.monotonic() + 15
        try:
            while True:
                colors = self.picture()
                seen = tuple(tuple(channel[row * WIDTH + WIDTH // 2] for channel in colors)
                             for row in (HEIGHT // 4, HEIGHT * 3 // 4))
                if seen in ((upper, lower), (lower, upper)):
                    return seen == (lower, upper)
                assert time.monotonic() < end, ("Weston does not show its own program's picture", seen)
        finally:
            client.terminate()
            client.wait()

    def close(self):
        if self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(10)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait()


def news(window, ms):
    said = re.fullmatch(r"events=(\d+) exposed=(\d+) closes=(\w+) w=\d+ h=\d+", window.told(NEWS, ms))
    assert said, "no news"
    return int(said[2]), said[3] == "true"


def shows(window, weston, name, rects):
    """A frame of the rectangles, drawn as the program does: again when it could not be shown at first."""
    numbers = " ".join(map(str, (len(rects), *(number for rect in rects for number in rect))))
    wanted, end = painted(rects, WIDTH, HEIGHT), time.monotonic() + 10
    window.process.stdin.write(f"{FRAME} {numbers}\n".encode())
    window.process.stdin.flush()
    window.line()
    while True:
        exposed, _ = news(window, 100)
        if exposed:
            window.process.stdin.write(f"{FRAME} {numbers}\n".encode())
            window.process.stdin.flush()
            window.line()
        elif weston.picture() == wanted:
            return
        assert time.monotonic() < end, (name, "Weston shows another picture", window.log[-3:])


def check(exe, weston):
    window = Program(exe, {"XDG_RUNTIME_DIR": weston.directory, "WAYLAND_DISPLAY": "in-weston"})
    try:
        if window.first == "window=none":
            print(f"event=card_weston status=skipped program={window.log[-1:]}")
            assert window.log[-1].startswith("event=platform_open status=rejected reason="), window.log
            return ABSENT
        assert window.first == f"window=open w={WIDTH} h={HEIGHT}", (window.first, window.log)
        news(window, 500)
        chance = random.Random(4)
        for k in range(12):
            shows(window, weston, k, [(0, 0, WIDTH, HEIGHT, chance.randrange(1 << 24))] + [
                (chance.randrange(WIDTH), chance.randrange(HEIGHT), chance.randrange(1, 400), chance.randrange(1, 400),
                 chance.randrange(1 << 24)) for _ in range(k)])
        # more frames than there are buffers, as fast as they can be asked for
        for k in range(300):
            window.told(FRAME, 0)
        shows(window, weston, "last", [(7, 9, 200, 100, 0x3366CC)])
        assert not [line for line in window.log if "frame_buffer" in line or "connection" in line], window.log
        # the compositor ends, and the window with it
        weston.close()
        end = time.monotonic() + 10
        while not news(window, 200)[1]:
            assert time.monotonic() < end, "the window does not close"
        assert window.log[-1] == "event=connection status=lost reason=closed fallback=window_closes", window.log
        window.process.stdin.write(b"3 0\n")
        window.process.stdin.flush()
        window.ends(stop=False)
    finally:
        window.close()
    renderer = re.search(r"GL renderer: (.*)", weston.said())
    print(f"event=card_weston status=passed upside_down={weston.upside_down} "
          f"renderer={renderer[1] if renderer else None!r}")
    return 0


def main():
    exe, weston = os.path.abspath(sys.argv[1]), (sys.argv[2:] or [""])[0]
    if not weston or not os.path.exists(weston):
        print("event=card_weston status=skipped reason=no_weston")
        return ABSENT
    # a Weston of its own for the first question: 15.0.1 may crash when a second window comes after one that is gone
    # (kiosk_shell_output_set_active_surface_tree)
    upside_down = in_weston(weston, lambda compositor: compositor.is_upside_down())
    if upside_down is None:
        return ABSENT
    return in_weston(weston, lambda compositor: check(exe, compositor), upside_down)


def in_weston(weston, run, upside_down=False):
    """What run answers of a new Weston; nothing when there can be none."""
    with tempfile.TemporaryDirectory(prefix="wl") as directory:
        os.chmod(directory, 0o700)
        compositor = Weston(weston, directory)
        try:
            if compositor.process.poll() is not None:
                print("event=card_weston status=skipped reason=weston_without_a_card")
                sys.stdout.write(compositor.said()[-800:])
                return None
            compositor.upside_down = upside_down
            return run(compositor)
        finally:
            compositor.close()


if __name__ == "__main__":
    sys.exit(main())
