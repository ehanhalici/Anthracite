"""Frames drawn by the processor in a Wayland window (src/surf_cpu_wl), as a compositor sees them
(tests/win_wl/fake_compositor.py, in this process): every pixel of every buffer it is shown, the parts that are
said to differ, which rows were written into the buffer for it, and that none is written while it is read. No
display is needed.

usage: verify_cpu_buffers.py <cpu_buffers_contracts> [name of a scenario ...]

The pictures are worked out here from the same rectangles, by what the test of the X11 window has for it
(tests/surf_cpu_x11/verify_cpu_window.py). A pixel's highest byte is shown by nobody: the compositor writes a mark
there before it gives a buffer back, and the rows that lost it are those the program wrote.
"""
import mmap
import os
import pathlib
import random
import resource
import sys

TESTS = pathlib.Path(__file__).parents[1]
sys.path[:0] = [str(TESTS / "win_wl"), str(TESTS / "surf_cpu_x11")]
import verify_wayland_window as wayland  # noqa: E402
from fake_compositor import Compositor, rule  # noqa: E402
from verify_cpu_window import BAND, BASE, bands_of, by_chance, check_chance, check_rows, colors, painted, runs  # noqa: E402

FRAME, PENDING, ANOTHER_RENDERER = wayland.FRAME, wayland.PENDING, 18
PARTS = 16              # FRAME_PARTS of src/win_wl/wl_surface.sats
MARK = 0x5A
SCENARIOS = []


def scenario(function):
    SCENARIOS.append(function)
    return function


class Reader(Compositor):
    """It reads a buffer from the frame that shows it on until it gives it back."""

    def __init__(self, *arguments, **ways):
        self.pools = []
        super().__init__(*arguments, **ways)

    def on_wl_shm_create_pool(self, shm, pool, fd, size):
        writes = os.dup(fd)
        super().on_wl_shm_create_pool(shm, pool, fd, size)
        pool.memory = mmap.mmap(writes, size)
        os.close(writes)
        self.pools.append(size)

    @staticmethod
    def content(buffer):
        assert buffer.stride == 4 * buffer.w, buffer.stride
        return buffer.memory[buffer.at:buffer.at + 4 * buffer.w * buffer.h]

    def commit_window(self, surface):
        frames = len(self.frames)
        super().commit_window(surface)
        for frame in self.frames[frames:]:
            frame["content"] = frame["buffer"].content = self.content(frame["buffer"])
        self.nothing_written()

    def nothing_written(self):
        for buffer in self.held:
            rule(self.content(buffer) == buffer.content, buffer, "was written while it is read")

    def release(self):
        buffer = self.held[0]
        rule(self.content(buffer) == buffer.content, buffer, "was written while it is read")
        self.mark(buffer)
        super().release()

    @staticmethod
    def mark(buffer):
        pixels = buffer.w * buffer.h
        buffer.memory[buffer.at + 3:buffer.at + 4 * pixels:4] = bytes([MARK]) * pixels

    def unread(self):
        """The buffers of frames that are not read now."""
        return [thing for thing in self.things.values() if thing.face.name == "wl_buffer" and not thing.busy]


def rows_written(content, w, h):
    """The rows without the mark; a band of them has it on all its pixels or on none."""
    marks, flags = content[3::4], []
    for top in range(0, h, BAND):
        found = set(marks[top * w:min(top + BAND, h) * w])
        assert found in ({MARK}, {255}), f"row {top}: {found}"
        flags.append(found == {255})
    return runs(flags, h)


def parts(rows, w):
    """What the compositor is told for those runs of rows: the last part there can be holds all that are left."""
    if len(rows) > PARTS:
        rows = [*rows[:PARTS - 1], (rows[PARTS - 1][0], rows[-1][1])]
    return [(0, top, w, end - top) for top, end in rows]


class Window(wayland.Window):
    """The window beside what it should show: when each band of rows changed last, and what each buffer has."""

    def __init__(self, exe, **ways):
        wayland.Compositor = Reader
        super().__init__(exe, **ways)
        self.w = self.h = self.frames = 0
        self.first_drawing()

    def first_drawing(self):
        """The drawings are counted from here on: nothing drawn before is known."""
        self.age = self.shown_age = 0
        self.size, self.bands, self.since = None, [], []

    def sized(self, w, h):
        self.expect("resize", x=w, y=h)
        self.w, self.h = w, h

    def draw(self, rects):
        """The program draws the rectangles and presents them: the rows that the window lacks then."""
        numbers = [str(number) for rect in rects for number in rect]
        self.process.stdin.write(f"{FRAME} {len(rects)} {' '.join(numbers)}\n".encode())
        self.process.stdin.flush()
        said = self.line()
        assert said == f"drawn w={self.w} h={self.h}", said
        self.settled()
        self.compositor.nothing_written()
        bands = bands_of(rects, self.w, self.h)
        if self.size != (self.w, self.h):
            self.size, self.bands, self.since = (self.w, self.h), [None] * len(bands), [0] * len(bands)
        self.age += bands != self.bands
        self.since = [before if a == b else self.age for a, b, before in zip(bands, self.bands, self.since)]
        self.bands = bands
        return self.changed_after(self.shown_age)

    def changed_after(self, age):
        return runs([since > age for since in self.since], self.h)

    def buffers(self):
        """Those a frame of the size could go into, by what the compositor said so far."""
        self.settled()
        self.told(PENDING)
        return [b for b in self.compositor.unread() if (b.w, b.h) == (self.w, self.h)]

    def newest(self):
        """The drawing that the best of them has; None when there is none, and a new one must be made."""
        return max((buffer.age for buffer in self.buffers()), default=None)

    def check_written(self, name, buffer, rects, content, newest):
        """The buffer has the picture, by as few rows as could be."""
        if newest is None:
            assert not hasattr(buffer, "age"), f"{name}: no buffer was free"
            wanted = [(0, self.h)]
        else:
            has = getattr(buffer, "age", "none")
            assert has == newest, f"{name}: into the buffer with the drawing {has}, not the one with {newest}"
            wanted = self.changed_after(newest)
        rows = rows_written(content, self.w, self.h)
        assert rows == wanted, f"{name}: the rows {rows} were written, not {wanted}"
        assert colors(content) == painted(rects, self.w, self.h), f"{name}: the pixels are not those of the picture"
        buffer.age = self.age

    def show(self, name, rects):
        """The compositor gets the frame, when it changes anything."""
        newest, c = self.newest(), self.compositor
        frames = len(c.frames)
        due = self.draw(rects)
        if not due:
            assert len(c.frames) == frames, f"{name}: a frame that changes nothing"
            return
        self.reach(lambda: len(c.frames) > frames, name)
        frame = c.frames[-1]
        assert len(c.frames) == frames + 1 and frame["size"] == (self.w, self.h), (name, frame["size"])
        self.check_written(name, frame["buffer"], rects, frame["content"], newest)
        assert frame["damage"] == parts(due, self.w), f"{name}: told {frame['damage']}, not {parts(due, self.w)}"
        self.shown_age, self.frames = self.age, self.frames + 1

    def not_shown(self, name, rects):
        frames = len(self.compositor.frames)
        assert self.draw(rects), f"{name}: it changes nothing"
        assert len(self.compositor.frames) == frames, f"{name}: it was shown"

    def show_later(self, name, rects):
        """The frame goes into a buffer, and the window does not take it."""
        newest, c = self.newest(), self.compositor
        self.not_shown(name, rects)
        written = [b for b in self.buffers() if set(c.content(b)[3::4]) != {MARK}]
        assert len(written) == 1, (name, written)
        self.check_written(name, written[0], rects, c.content(written[0]), newest)
        c.mark(written[0])

    def ends(self, log=()):
        self.compositor.nothing_written()
        assert self.log == list(log), self.log
        super().ends()


# ---- What is written and what is told ----------------------------------------------------


@scenario
def rows(exe):
    with Window(exe) as w:
        w.sized(1100, 720)
        check_rows(w)
        check_chance(w, 40)
        # two buffers in turn are enough for a compositor that gives back what it does not show
        assert len(w.compositor.pools) == 2, w.compositor.pools
        assert w.frames > 30, w.frames
        w.quiet()
        w.ends()


@scenario
def buffers_come_back_in_any_order(exe):
    chance = random.Random(5)
    with Window(exe, gives_back=False) as w:
        c = w.compositor
        w.sized(1100, 720)
        rects = [by_chance(chance, w.w, w.h) for _ in range(12)]
        for n in range(80):
            for _ in range(chance.randrange(3)):
                rects[chance.randrange(len(rects))] = by_chance(chance, w.w, w.h)
            most = chance.randrange(4)
            while len(c.held) > most:
                c.held.insert(0, c.held.pop(chance.randrange(len(c.held))))
                c.release()
            w.show(f"frame_{n}", rects)
        assert len(c.pools) == 4, c.pools
        w.ends()


@scenario
def another_renderer(exe):
    with Window(exe) as w:
        w.sized(1100, 720)
        for n in range(6):
            w.show(f"before_{n}", [*BASE, (10 * n, 300, 9, 9, 0xFFFFFF)])
        assert w.told(ANOTHER_RENDERER) == "renderer=another"
        w.first_drawing()
        w.buffers()
        for buffer in w.compositor.unread() + w.compositor.held:
            buffer.age = 0
        for n in range(4):
            w.show(f"after_{n}", [(5 * n, 500, 9, 9, 0x00FF00)])
        w.ends()


# ---- Frames that cannot be shown ---------------------------------------------------------


@scenario
def every_buffer_is_read(exe):
    with Window(exe, gives_back=False) as w:
        c = w.compositor
        w.sized(1100, 720)
        for n in range(4):
            w.show(f"frame_{n}", [*BASE, (0, 100 * n, 30, 30, 0x111111 * n)])
        w.quiet()
        assert len(c.held) == 4, c.held
        w.not_shown("no_place", [*BASE, (0, 600, 30, 30, 0xABCDEF)])
        w.quiet()
        w.not_shown("no_place_still", [*BASE, (0, 620, 30, 30, 0xABCDEF)])
        w.quiet()
        c.release()
        w.expect("expose")
        w.show("the_last_one", [*BASE, (0, 620, 30, 30, 0xABCDEF)])
        w.quiet()
        w.ends()


@scenario
def a_size_that_is_past(exe):
    with Window(exe) as w:
        c = w.compositor
        w.sized(1100, 720)
        w.show("first", BASE)
        c.configure(900, 500)
        w.sized(900, 500)
        c.configure(800, 600)
        assert w.news(1000)
        # the window has neither size any more: the frame is in a buffer, and is not shown
        w.show_later("past", BASE)
        # it is to have that size after all, before the program draws in the other one
        w.sized(800, 600)
        w.expect("expose")
        c.configure(900, 500)
        w.sized(900, 500)
        w.show("back", [*BASE, (300, 200, 100, 50, 0x336699)])
        assert c.frames[-1]["damage"] == [(0, 0, 900, 500)], c.frames[-1]["damage"]
        assert not c.xdg.configures, c.xdg.configures
        w.show("later", BASE)
        w.show("later_still", [*BASE, (300, 200, 100, 50, 0x336699)])
        w.quiet()
        w.ends()


@scenario
def a_compositor_that_does_not_listen(exe):
    with Window(exe) as w:
        c = w.compositor
        w.sized(1100, 720)
        w.show("first", BASE)
        w.show("second", [*BASE, (0, 100, 30, 30, 0x111111)])
        w.settled()
        # the socket fills with answers, and then the window takes no more questions
        c.reads, quiet = False, 0
        for k in range(600):
            for serial in range(100 * k, 100 * k + 100):
                c.send(c.one("xdg_wm_base"), "ping", serial)
            c.together()
        while quiet < 50:
            waits = sum(len(data) for data, _ in c.waiting)
            w.told(PENDING)
            quiet = quiet + 1 if sum(len(data) for data, _ in c.waiting) == waits else 0
        assert waits > 0, "the socket was never full"
        w.show_later("jammed", [*BASE, (0, 200, 30, 30, 0x222222)])
        w.show_later("jammed_still", [*BASE, (0, 300, 30, 30, 0x333333)])
        c.reads = True
        w.reach(lambda: len(c.pongs) == 60000, "every answer", 30)
        w.expect("expose")
        w.show("heard", [*BASE, (0, 300, 30, 30, 0x333333)])
        w.show("after", BASE)
        w.quiet()
        w.ends()


@scenario
def no_memory(exe):
    with Window(exe) as w:
        c, pid = w.compositor, w.process.pid
        w.sized(1100, 720)
        w.show("first", BASE)
        c.configure(1200, 800)
        w.sized(1200, 800)
        # the memory is behind a descriptor, and there is to be none
        before = resource.prlimit(pid, resource.RLIMIT_NOFILE)
        taken = {int(number) for number in os.listdir(f"/proc/{pid}/fd")}
        first_free = min(set(range(len(taken) + 1)) - taken)
        resource.prlimit(pid, resource.RLIMIT_NOFILE, (first_free, before[1]))
        w.not_shown("refused", BASE)
        resource.prlimit(pid, resource.RLIMIT_NOFILE, before)
        w.quiet()
        c.release()
        w.expect("expose")
        w.show("given", BASE)
        w.show("next", [*BASE, (0, 300, 30, 30, 0x333333)])
        w.ends([f"event=frame_memory status=refused words={1200 * 800} fallback=later_frame"])


# ---- Sizes -------------------------------------------------------------------------------


@scenario
def sizes(exe):
    with Window(exe) as w:
        c = w.compositor
        w.sized(1100, 720)
        w.show("first", BASE)
        for width, height in ((1300, 900), (1301, 901), (700, 450), (333, 17), (40, 1), (1, 40), (1, 1), (1500, 950),
                              (1100, 720)):
            c.configure(width, height)
            w.sized(width, height)
            for n, rects in enumerate((BASE, BASE, [*BASE, (0, 0, 20, 20, 0xFFFFFF)], BASE)):
                w.show(f"size_{width}_{height}_{n}", rects)
        w.quiet()
        w.ends()


@scenario
def a_window_that_grows(exe):
    with Window(exe) as w:
        c = w.compositor
        w.sized(1100, 720)
        w.show("first", BASE)
        for width in range(1101, 1300):
            c.configure(width, 720)
            w.sized(width, 720)
            w.show(f"width_{width}", BASE)
        # each of the two memories is made, and made larger once
        assert len(c.pools) == 4 and max(c.pools) <= 4 * 1300 * 720 * 5 // 4, c.pools
        w.ends()


@scenario
def the_end_while_buffers_are_read(exe):
    with Window(exe, gives_back=False) as w:
        w.sized(1100, 720)
        for n in range(3):
            w.show(f"frame_{n}", BASE[:n])
        w.ends()


if __name__ == "__main__":
    wayland.SCENARIOS[:] = SCENARIOS
    sys.exit(wayland.main())
