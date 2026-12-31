"""A program killed (SIGKILL) at any moment of its saves while another program writes the same note.

The runner saves the note over and over and tells each step; this program puts texts of its own into the note
meanwhile, each time by a change of places, so it knows what it took out, and kills the runner at a random
moment, up to a few times: half of the kills just after a new text is whole beside the note, when the names
change. Then the folder is opened as a vault is, and every text must be somewhere a user
sees it: each one is in a note, or was taken out by this program, or was read by the runner before it saved
over it. No note is half a text and nothing hidden is left.
usage: verify_note_kill.py <note_replace_contracts> [<seconds> [<folder>]]
"""
import ctypes
import errno
import os
import random
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import refuse  # tests/support/refuse.py
import trace  # tests/support/trace.py
from verify_note_replace import staged_name

NOREPLACE, EXCHANGE = 1, 2
SECONDS = 6
# What the file system does not know: nothing, or renameat2 (a second link takes a free name then).
LACKING = {"nothing": {}, "renameat2": {trace.RENAMEAT2: errno.EINVAL}}


def renamed(source, target, flags):
    """renameat2; False when there is nothing to change places with, or something in the way."""
    if trace.LIBC.renameat2(trace.AT_FDCWD, os.fsencode(source), trace.AT_FDCWD, os.fsencode(target), flags) == 0:
        return True
    if ctypes.get_errno() in (errno.ENOENT, errno.EEXIST):
        return False
    raise OSError(ctypes.get_errno(), "renameat2")


class Round:
    """One folder: a note, the runner saving it, killed a few times, and this program writing meanwhile."""

    def __init__(self, exe, root, lacking, number):
        self.exe, self.lacking, self.number = exe, lacking, number
        self.place = Path(tempfile.mkdtemp(dir=root))
        self.mine = Path(tempfile.mkdtemp(dir=root))
        self.note = self.place / "not.md"
        self.written = ["başlangıç"]
        self.note.write_text(self.written[0])
        self.taken = set()          # texts this program took out of the note
        self.told = {"over": set(), "done": set()}

    def put(self):
        """This program's next text into the note, what it held out of it."""
        text = f"onların {self.number} {len(self.written):06}"
        staged = self.mine / "yeni"
        staged.write_text(text)
        if renamed(staged, self.note, EXCHANGE):
            self.taken.add(staged.read_text())
            self.written.append(text)
        elif renamed(staged, self.note, NOREPLACE):
            self.written.append(text)

    def save_until_killed(self, word):
        runner = subprocess.Popen([self.exe, "-save", str(self.note), word], stdout=subprocess.PIPE,
                                  preexec_fn=(lambda: refuse.refuse(self.lacking)) if self.lacking else None)
        first = runner.stdout.readline()
        end = time.monotonic() + random.uniform(0, 0.04)
        pause = random.choice((0, 0.0005, 0.002, 0.01, 0.05))      # often in the way of a save, or seldom
        while time.monotonic() < end:
            self.put()
            time.sleep(pause)
        if random.random() < 0.5:
            self.wait_for_text()
        os.kill(runner.pid, signal.SIGKILL)
        lines = (first + runner.stdout.read()).decode(errors="replace").splitlines()
        runner.wait()
        for line in lines:          # the last one may be cut
            how, _, text = line.partition(" ")
            if how in self.told:
                self.told[how].add(text)

    def wait_for_text(self):
        """Up to the moment a save has written its text, with one more text of this program at times, and a
        little on."""
        name = staged_name(self.note.name.encode(), 1).replace(b"-staged-", b"-new-")
        made = os.fsencode(self.place) + b"/" + name
        end = time.monotonic() + 0.05
        while time.monotonic() < end and not os.access(made, os.F_OK):
            pass
        if random.random() < 0.3:
            self.put()
        end = time.perf_counter() + random.uniform(0, 0.0001)
        while time.perf_counter() < end:
            pass

    def opened(self):
        out = subprocess.run([self.exe, "-open", str(self.place)], capture_output=True, text=True)
        assert out.returncode == 0 and "buf_errors=0" in out.stdout, out
        return out.stdout.count("\nrecovered ") + out.stdout.startswith("recovered ")

    def check(self):
        notes = {p.name: p.read_text() for p in self.place.iterdir()}
        hidden = [name for name in notes if name.startswith(".")]
        assert not hidden, f"hidden after the opening: {hidden}"
        texts = set(notes.values())
        whole = re.compile(r"başlangıç|onların \d+ \d{6}|bizim \d+-\d+ \d{6}")
        assert all(whole.fullmatch(text) for text in texts), notes
        known = texts | self.taken | self.told["over"]
        lost = [text for text in [*self.written, *self.told["done"]] if text not in known]
        assert not lost, f"lost: {lost}\nnotes: {notes}"


def main():
    if not 2 <= len(sys.argv) <= 4:
        print("usage: verify_note_kill.py <executable> [<seconds> [<folder>]]", file=sys.stderr)
        return 2
    if not trace.is_supported(sys.argv[1]):
        print("SKIP needs x86-64 Linux")
        return 77
    seconds = float(sys.argv[2]) if len(sys.argv) > 2 else SECONDS
    seed = random.randrange(1 << 32)
    random.seed(seed)
    root = Path(tempfile.mkdtemp(prefix="anthracite-note-kill-", dir=sys.argv[3] if len(sys.argv) > 3 else None))
    try:
        for name, lacking in LACKING.items():
            end = time.monotonic() + seconds / len(LACKING)
            rounds = kills = saves = writes = recovered = 0
            while time.monotonic() < end:
                one = Round(sys.argv[1], root, lacking, rounds)
                for kill in range(random.randint(1, 4)):
                    one.save_until_killed(f"bizim {rounds}-{kill}")
                    kills += 1
                recovered += one.opened()
                writes += len(one.written)
                saves += len(one.told["done"])
                try:
                    one.check()
                except AssertionError:
                    print(f"event=note_kill status=failed lacks={name} seed={seed} folder={one.place}")
                    root = None
                    raise
                shutil.rmtree(one.place)
                shutil.rmtree(one.mine)
                rounds += 1
            assert recovered or seconds <= 5 * SECONDS, "nothing was ever recovered: the kills miss the saves"
            print(f"event=note_kill status=ok lacks={name} rounds={rounds} kills={kills} saves={saves} "
                  f"writes={writes} recovered={recovered}")
    finally:
        if root:
            shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
