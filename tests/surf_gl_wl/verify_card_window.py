"""Frames drawn with OpenGL in a Wayland window (src/surf_gl_wl), as the compositor gets them: this process is the
compositor (tests/win_wl/fake_compositor.py), and it reads the buffers of the graphics card itself. No display is
needed, but a render node of a card is.

usage: verify_card_window.py <card_window_contracts> [<generated tables> <source tables> [kept directory]] [name ...]

Every scenario runs once for each render node. 77 when there is none that can be opened, or no card whose driver
OpenGL frames can be made with: which one, and the program's own words for it, are told.

What the pixels should be is worked out here (flat rectangles) or read back by the program before the frame leaves
it (the scenes). The card is asked for buffers whose rows follow one another (the modifier 0), which this process can
map.
"""
import fcntl
import glob
import hashlib
import mmap
import os
import pathlib
import random
import re
import struct
import sys
import time

TESTS = pathlib.Path(__file__).resolve().parents[1]
sys.path[:0] = [str(TESTS / "win_wl"), str(TESTS / "surf_cpu_x11")]
import verify_wayland_window as windows  # noqa: E402
from fake_compositor import EVERYTHING, Broken, Compositor, rule  # noqa: E402
from verify_cpu_window import painted  # noqa: E402

FRAME, NEWS, END, SCENE = 1, 2, 3, 4
XRGB = 0x34325258
LINEAR, UNSAID = 0, 0x00FFFFFFFFFFFFFF
ABSENT = 77
DMA_BUF_SYNC, READING, DONE = 0x40086200, 1, 5      # linux/dma-buf.h
SIZE = (1100, 720)
FRAMES_OUT = 3          # FRAMES_OUT_MAX of src/surf_gl_wl/surf_state.sats
SCENARIOS = []


def scenario(function):
    SCENARIOS.append(function)
    return function


class Memory:
    """A buffer of the card, as this side has it: its descriptor, which stays open until the buffer goes."""

    def __init__(self, fd, w, h, first, stride, modifier):
        self.fd, self.w, self.h, self.first, self.stride, self.modifier = fd, w, h, first, stride, modifier
        self.name = os.fstat(fd).st_ino
        self.bytes = os.lseek(fd, 0, os.SEEK_END)
        rule(first + stride * h <= self.bytes, "a buffer of", w, h, "beyond its memory:", first, stride, self.bytes)

    def pixels(self):
        """The rows from the top, four bytes to a pixel, once the card has drawn them."""
        assert self.modifier == LINEAR
        fcntl.ioctl(self.fd, DMA_BUF_SYNC, struct.pack("=Q", READING))
        try:
            with mmap.mmap(self.fd, self.bytes, prot=mmap.PROT_READ) as memory:
                rows = [memory[at:at + 4 * self.w]
                        for at in range(self.first, self.first + self.h * self.stride, self.stride)]
        finally:
            fcntl.ioctl(self.fd, DMA_BUF_SYNC, struct.pack("=Q", DONE))
        return b"".join(rows)

    def digest(self):
        return hashlib.sha256(self.pixels()).digest() if self.modifier == LINEAR else None

    def close(self):
        os.close(self.fd)


class CardCompositor(Compositor):
    """It keeps what a buffer of the card is made of, and looks that nothing draws in one it reads."""

    def on_zwp_linux_buffer_params_v1_add(self, params, fd, plane, offset, stride, high, low):
        rule(plane == 0, "a second plane")
        params.kept = os.dup(fd)
        super().on_zwp_linux_buffer_params_v1_add(params, fd, plane, offset, stride, high, low)

    def on_zwp_linux_buffer_params_v1_create_immed(self, params, buffer, w, h, form, flags):
        super().on_zwp_linux_buffer_params_v1_create_immed(params, buffer, w, h, form, flags)
        offset, stride, modifier = params.planes[0]
        rule(form == XRGB and stride >= 4 * w, "a buffer of the format", form, "with rows of", stride)
        told = [modifier for _, rows in self.card[2] for modifier in rows_of(self.card[0], rows)]
        rule(modifier in told, "a buffer with a modifier that was not told:", hex(modifier))
        buffer.dma = Memory(params.kept, w, h, offset, stride, modifier)

    def on_wl_buffer_destroy(self, buffer):
        super().on_wl_buffer_destroy(buffer)
        if getattr(buffer, "dma", None):
            buffer.dma.close()

    def commit_window(self, surface):
        coming = surface.attached
        if coming not in ("nothing", None) and surface.began:
            rule(coming.dma.name not in [held.dma.name for held in self.held], "a frame in a buffer that is read")
            coming.kept = coming.dma.digest()
        super().commit_window(surface)

    def release(self):
        self.untouched()
        super().release()

    def untouched(self):
        """What is read is what was shown."""
        for held in self.held:
            rule(held.dma.digest() == held.kept, held, "was drawn into while it was read")


windows.Compositor = CardCompositor


def rows_of(table, rows):
    """The modifiers of those rows of a format table."""
    return [struct.unpack_from("=IIQ", table, 16 * row)[2] for row in rows]


def card_of(device, *modifiers):
    """What the compositor tells of the card: its device, and the format of the frames with each modifier."""
    table = b"".join(struct.pack("=IIQ", XRGB, 0, modifier) for modifier in modifiers)
    device = struct.pack("=Q", device)
    return table, device, [(device, list(range(len(modifiers))))]


class Drawn(windows.Window):
    """The program that draws, and the compositor it draws for."""

    def __init__(self, exe, node, *modifiers, tables=(), opens=True, **ways):
        self.tables = tables
        ways.setdefault("card", card_of(os.stat(node).st_rdev if isinstance(node, str) else node,
                                        *(modifiers or (LINEAR,))))
        try:
            super().__init__([exe, *tables] if tables else exe, opens=opens and not tables, **ways)
        except BaseException:
            if hasattr(self, "process"):
                self.close()
            raise
        if tables:
            assert self.first == "event=scene_text face=true engine=true", (self.first, self.log)
            self.first = self.line()
            assert self.first.startswith("window=open"), (self.first, self.log)
        self.taken = 0

    def news(self, ms=0):
        """The events there were, and how many of them asked for a frame."""
        said = re.fullmatch(r"events=(\d+) exposed=(\d+) closes=(\w+) w=(\d+) h=(\d+)", self.told(NEWS, ms))
        assert said, "no news"
        self.size, self.closes = (int(said[4]), int(said[5])), said[3] == "true"
        return int(said[1]), int(said[2])

    def draws(self, rects=()):
        """A frame of the rectangles; what the compositor got for it, or nothing."""
        self.process.stdin.write((" ".join(map(str, (FRAME, len(rects), *(n for rect in rects for n in rect)))) +
                                  "\n").encode())
        self.process.stdin.flush()
        said = self.line()
        assert re.fullmatch(r"frame w=\d+ h=\d+", said), said
        return self.arrived()

    def arrived(self):
        """The frame that came since the last one that was looked at."""
        for _ in range(3):
            self.told(NEWS, -1)
            self.turn()
        frames = self.compositor.frames
        assert len(frames) - self.taken <= 1, "more than one frame for one"
        if len(frames) == self.taken:
            return None
        self.taken = len(frames)
        return frames[-1]

    def shows(self, name, rects):
        """The same, pixel by pixel."""
        frame = self.draws(rects)
        assert frame, (name, "nothing was shown", self.log[-3:])
        w, h = frame["size"]
        got = frame["buffer"].dma.pixels()
        assert (got[0::4], got[1::4], got[2::4]) == painted(rects, w, h), (name, "the picture is another")
        assert frame["damage"] == [(0, 0, w, h)], (name, frame["damage"])
        return frame

    def told(self, what, number=0):
        said = super().told(what, number)
        self.counted = getattr(self, "counted", 0) + int(re.search(r" exposed=(\d+)|$", said)[1] or 0)
        return said

    def asked(self):
        """How often the program was told to draw since the last time this was asked."""
        counted, self.counted = getattr(self, "counted", 0), 0
        return counted

    def descriptors(self):
        return len(os.listdir(f"/proc/{self.process.pid}/fd"))

    def done(self):
        self.compositor.untouched()
        self.process.stdin.write(b"3 0\n")
        self.process.stdin.flush()
        self.ends(stop=False)


def pictures(count, w, h, seed):
    """Some rectangles for each of so many frames, no two alike."""
    chance = random.Random(seed)
    for k in range(count):
        yield [(0, 0, w, h, chance.randrange(1 << 24))] + \
            [(chance.randrange(w), chance.randrange(h), chance.randrange(1, w), chance.randrange(1, h),
              chance.randrange(1 << 24)) for _ in range(k % 7)]


# ---- Frames ------------------------------------------------------------------------------


@scenario
def frames_in_a_row(exe, node):
    with Drawn(exe, node) as w:
        assert w.first == "window=open w=%d h=%d" % SIZE, w.first
        w.shows("ground", [])
        for k, rects in enumerate(pictures(40, *SIZE, 1)):
            frame = w.shows(k, rects)
            assert frame["size"] == SIZE, frame["size"]
            if k == 8:
                open_then = w.descriptors()
        assert w.descriptors() == open_then, (w.descriptors(), open_then)
        assert w.log == [], w.log
        w.done()


@scenario
def a_compositor_that_keeps_what_it_got(exe, node):
    """No frame goes into a buffer that is read; without one there is no frame, and the program is told to draw as
    soon as one comes back."""
    with Drawn(exe, node, gives_back=False) as w:
        c = w.compositor
        frames = pictures(30, *SIZE, 2)
        w.news()
        for _ in range(4):
            while w.draws(next(frames)):
                c.untouched()
            assert 1 <= len(c.held) <= FRAMES_OUT, len(c.held)
            w.asked()
            assert w.draws(next(frames)) is None
            time.sleep(0.05)
            assert (w.news(50), w.asked()) == ((0, 0), 0), "told to draw where nothing can be shown"
            c.untouched()
            for _ in range(len(c.held)):
                c.release()
            w.turn()
            w.news(1000)
            assert w.asked() >= 1, "not told to draw when a buffer came back"
        assert w.log == [], w.log
        w.done()


# ---- Sizes -------------------------------------------------------------------------------


def resized(w, size):
    w.compositor.configure(*size)
    end = time.monotonic() + 10
    while w.news(100) and w.size != size:
        assert time.monotonic() < end, ("the size does not come", size, w.size)


@scenario
def sizes_one_after_the_other(exe, node):
    chance = random.Random(3)
    with Drawn(exe, node) as w:
        for k in range(30):
            size = (chance.randrange(640, 2000), chance.randrange(400, 1300))
            resized(w, size)
            assert w.shows(size, next(pictures(1, *size, k)))["size"] == size
            if k == 8:
                open_then = w.descriptors()
        assert w.descriptors() <= open_then, (w.descriptors(), open_then)
        # sizes that come faster than frames
        for k in range(20):
            resized(w, (700 + 13 * k, 500))
        assert w.shows("last", [])["size"] == (700 + 13 * 19, 500)
        assert w.log == [], w.log
        w.done()


@scenario
def sizes_while_the_frames_are_read(exe, node):
    """A surface of an earlier size stays for as long as a frame of it is read, and there is an end to them."""
    with Drawn(exe, node, gives_back=False) as w:
        c = w.compositor
        w.shows("first", [])
        for k in range(12):
            resized(w, (800 + 20 * k, 600))
            w.draws([(0, 0, 400, 300, 0x123456 + k)])
            c.untouched()
        assert 2 <= len(c.held) <= 4, len(c.held)
        kept = w.descriptors()
        while len(c.held) > 1:
            c.release()
        w.news(1000)
        assert w.shows("after", [(1, 2, 3, 4, 0xFF00FF)])["size"] == (800 + 20 * 11, 600)
        for k in range(12):
            c.release()
            w.news(1000)
            w.shows(k, [])
        assert w.descriptors() <= kept, (w.descriptors(), kept)
        assert w.log == [], w.log
        w.done()


@scenario
def a_size_no_card_has(exe, node):
    """Nothing is shown, it is told once, and nothing goes round in a circle; the next size is as ever."""
    with Drawn(exe, node) as w:
        w.shows("before", [])
        resized(w, (100000, 500))
        w.asked()
        for _ in range(5):
            assert w.draws([]) is None, "a frame of a size that cannot be"
        failed = [line for line in w.log if "event=frame_buffer status=failed" in line]
        assert len(failed) == 1 == len(w.log), w.log
        for _ in range(5):
            w.news(20)
        assert w.asked() == 0, "asked to draw what cannot be shown"
        resized(w, (900, 700))
        assert w.shows("after", [(5, 5, 50, 50, 0x00FF00)])["size"] == (900, 700)
        resized(w, SIZE)
        w.shows("first again", [])
        assert len(w.log) == 1, w.log
        w.done()


# ---- What is missing ---------------------------------------------------------------------


def refused(exe, node, reason, *modifiers, **ways):
    with Drawn(exe, node, *modifiers, opens=False, **ways) as w:
        assert w.first == "window=none", w.first
        assert w.log == [f"event=platform_open status=rejected reason={reason}"], (w.log, reason)
        w.ends(stop=False)


@scenario
def what_is_missing_is_told(exe, node):
    refused(exe, node, "no_card_buffers", offered={k: v for k, v in EVERYTHING.items() if k != "zwp_linux_dmabuf_v1"})
    refused(exe, 0, "no_render_node")
    refused(exe, os.makedev(4095, 1048575), "no_render_node")
    # of a card that is none: the kernel's /dev/null
    refused(exe, os.stat("/dev/null").st_rdev, "no_render_node")
    # a modifier of a maker that there is not
    refused(exe, node, "no_common_modifier", 0x7F00000000000001)


@scenario
def the_other_node_of_the_card(exe, node):
    """A compositor may name the node that shows pictures; the program opens the one that only draws."""
    number = os.stat(node).st_rdev
    others = glob.glob(f"/sys/dev/char/{os.major(number)}:{os.minor(number)}/device/drm/card*/dev")
    if not others:
        print(f"event=scenario status=skipped reason=no_other_node node={node}")
        return
    major, minor = map(int, pathlib.Path(others[0]).read_text().split(":"))
    with Drawn(exe, os.makedev(major, minor)) as w:
        w.shows("one", [(10, 20, 30, 40, 0xFEDCBA)])
        opened = [os.readlink(f"/proc/{w.process.pid}/fd/{fd}") for fd in os.listdir(f"/proc/{w.process.pid}/fd")]
        assert node in opened, opened
        assert not [path for path in opened if path.startswith("/dev/dri/card")], opened
        w.done()


@scenario
def pixels_that_lie_as_the_driver_likes(exe, node):
    """A compositor that takes them without being told how gets them so; a driver that makes no surface then has
    that told, and the window does not open."""
    with Drawn(exe, node, UNSAID, opens=False) as w:
        if w.first == "window=none":
            assert w.log == ["event=platform_open status=rejected reason=card_surface_failed"], w.log
            w.ends(stop=False)
            print(f"event=scenario status=refused reason=card_surface_failed node={node}")
            return
        frame = w.draws([])
        assert frame["buffer"].dma.modifier == UNSAID, frame
        w.done()


# ---- The end -----------------------------------------------------------------------------


@scenario
def the_compositor_goes(exe, node):
    for shown in (0, 1, 3):
        with Drawn(exe, node, gives_back=False) as w:
            w.news()
            for _ in range(shown):
                w.draws([])
            w.compositor.link.close()
            w.compositor.closed_by_client, w.compositor.waiting = True, []
            w.compositor.held.clear()
            w.news(1000)
            assert w.closes, w.log
            assert w.log == ["event=connection status=lost reason=closed fallback=window_closes"], w.log
            # what is drawn after the end goes nowhere, and is no error
            w.draws([(1, 1, 9, 9, 0xFFFFFF)])
            w.done()


@scenario
def buffers_that_are_read_at_the_end(exe, node):
    with Drawn(exe, node, gives_back=False) as w:
        w.news()
        for rects in pictures(3, *SIZE, 5):
            w.draws(rects)
        resized(w, (800, 600))
        w.draws([])
        assert w.compositor.held
        w.done()


# ---- What the program draws --------------------------------------------------------------


def scenes(exe, node, tables, kept=None):
    """Text, pictures, round corners and blur (tests/gfx/draw_scenes.hats): the compositor gets what the card drew,
    byte for byte. With a directory the frames are left there, a file for each scene and card."""
    count = 0
    with Drawn(exe, node, tables=tables) as w:
        while (said := re.fullmatch(r"scene=(\w+)(?: sum=(\d+))?", w.told(SCENE, count))) and said[1] != "none":
            frame = w.arrived()
            assert frame and frame["size"] == SIZE, (said[1], frame)
            pixels = frame["buffer"].dma.pixels()
            assert int(said[2]) == color_sum(pixels), (said[1], "the compositor has another picture")
            if kept:
                pathlib.Path(kept, f"{said[1]}.{os.path.basename(node)}").write_bytes(pixels)
            count += 1
        assert said and count == 10, (said, count)
        assert w.log == [], w.log
        w.done()


def color_sum(pixels):
    """What the program tells of a picture: red, green and blue of each pixel, the rows from the top."""
    total = 0
    for blue, green, red in zip(pixels[0::4], pixels[1::4], pixels[2::4]):
        total = (((total * 31 + red) * 31 + green) * 31 + blue) % 65521
    return total


def nodes(exe):
    """The render nodes whose driver makes frames; why another one does not is told."""
    for node in sorted(glob.glob("/dev/dri/renderD*")):
        if not os.access(node, os.R_OK | os.W_OK):
            print(f"event=card status=skipped node={node} reason=cannot_be_opened")
            continue
        with Drawn(exe, node, opens=False) as w:
            if w.first != "window=none":
                yield node
                w.done()
                continue
        print(f"event=card status=skipped node={node} program={w.log[-1:]}")


def main():
    exe, *rest = sys.argv[1:]
    exe = os.path.abspath(exe)
    tables = [part for part in rest if os.path.exists(part)]
    wanted = [part for part in rest if part not in tables]
    runs = [(run.__name__, run) for run in SCENARIOS]
    if len(tables) >= 2:
        runs.append(("scenes", lambda exe, node: scenes(exe, node, tables[:2], *tables[2:])))
    there, failed, count = list(nodes(exe)), 0, 0
    if not there:
        print("event=card_window status=skipped reason=no_card")
        return ABSENT
    for node in there:
        for name, run in runs:
            if wanted and name not in wanted:
                continue
            start = time.monotonic()
            count += 1
            try:
                run(exe, node)
            except (AssertionError, Broken) as error:
                failed += 1
                print(f"scenario={name} node={node} status=failed {type(error).__name__}: {error}", flush=True)
                if len(wanted) == 1:
                    raise
            else:
                print(f"scenario={name} node={node} status=passed seconds={time.monotonic() - start:.2f}", flush=True)
    print(f"event=card_window nodes={len(there)} scenarios={count} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
