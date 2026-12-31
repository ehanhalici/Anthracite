"""The replacement of a note (NeedReplace) while another program writes, moves or removes it.

The runner is traced (ptrace) and stopped at the calls that give its new text the note's name; the
other program's step is made there, so every order of the two is tried and none is left to time.
Whatever the order, a text the runner did not know of is never lost: it is in the note, or in a note of
its own beside it.
usage: verify_note_replace.py <note_replace_contracts>
"""
import errno
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

OLD, MINE, THEIRS, NEWER = "eski\n", "benim\n", "onların\n", "en yeni\n"


RECOVERED = "not (kurtarılan).md"
SWAP, TAKE, LINK = "swap", "take", "link"           # the changes of names a file system may not know
RENAME_EXCHANGE = 2


def step_of(regs):
    """The change of names a call makes, None for any other call."""
    number = trace.call_of(regs)
    if number == trace.RENAMEAT2:
        return SWAP if regs[trace.R8] & RENAME_EXCHANGE else TAKE
    return LINK if number == trace.LINK else None


def replace(exe, note, was, steps=None, refused=()):
    """Runs the runner; returns its answer as a dict. The new text first gets its name beside the note (call
    0); steps[n] is called before the nth change of names after it (renameat2, link) when n is a whole
    number, after it when it is n + 0.5. refused: the changes the file system does not know."""
    steps = dict(steps or {})
    process = trace.start([exe, str(note), was, MINE], stdout=subprocess.PIPE, text=True)
    count = -1

    def visit(regs, entering):
        nonlocal count
        if entering and step_of(regs):
            count += 1
            steps.pop(count, lambda: None)()
            visit.inside, visit.refused = True, step_of(regs) in refused
            if visit.refused:
                trace.skip_call(regs)
            return visit.refused
        if entering or not visit.inside:
            return False
        visit.inside = False
        if visit.refused:
            trace.answer_error(regs, errno.EINVAL)
        steps.pop(count + 0.5, lambda: None)()
        return visit.refused

    visit.inside = visit.refused = False
    code = trace.follow(process, visit)
    out = process.stdout.read()
    assert code == 0, f"exit {code}: {out}"
    assert not steps, f"steps not reached: {sorted(steps)} of {count} calls\n{out}"
    lines = [line for line in out.splitlines() if line.startswith("event=note_replace")]
    assert len(lines) == 2 and lines[1] == "event=note_replace buf_errors=0", out
    answer, _, kept = lines[0].partition(" kept=")
    return dict((word.split("=", 1) for word in answer.split()), kept=kept)


def folder(root):
    return Path(tempfile.mkdtemp(dir=root))


def note_in(place, text=OLD):
    note = place / "not.md"
    if text is not None:
        note.write_text(text)
    return note


def moves(note, text):
    """Another program puts its own file over the note, from a folder of its own."""
    def step():
        other = note.parent.parent / "başka"
        other.write_text(text)
        os.rename(other, note)
    return step


def writes(note, text):
    """Another program writes into the note's file."""
    return lambda: note.write_text(text)


def holds(note, text, recovered=None):
    """The note holds text and the recovered note the other one (None: there is none); nothing else is left
    beside it."""
    found = {p.name: p.read_text() for p in note.parent.iterdir()}
    wanted = {note.name: text, RECOVERED: recovered}
    assert found == {name: text for name, text in wanted.items() if text is not None}, found


def is_stamped(answer, note):
    return int(answer["inode"]) == note.stat().st_ino


def nobody_else(exe, root):
    note = note_in(folder(root))
    answer = replace(exe, note, OLD)
    assert answer["status"] == "done" and answer["changes"] == "2", answer
    assert is_stamped(answer, note)
    holds(note, MINE)


def before_the_step(exe, root):
    """Written after the runner read the note: put back, refused."""
    for other in (moves, writes):
        note = note_in(folder(root))
        answer = replace(exe, note, OLD, {1: other(note, THEIRS)})
        assert answer["status"] == "foreign", answer
        holds(note, THEIRS)


def after_the_step(exe, root):
    """Another program's file over ours: it stays, and our stamp is not that file's."""
    note = note_in(folder(root))
    answer = replace(exe, note, OLD, {1.5: moves(note, THEIRS)})
    assert answer["status"] == "done", answer
    assert not is_stamped(answer, note)
    holds(note, THEIRS)


def before_and_after(exe, root):
    """A second file of the other program while its first is put back: the newer one stays, and the first is
    in a note of its own."""
    for at in (1.5, 2):
        note = note_in(folder(root))
        answer = replace(exe, note, OLD, {1: moves(note, THEIRS), at: moves(note, NEWER)})
        assert answer["status"] == "foreign", answer
        holds(note, NEWER, THEIRS)


def not_put_back(exe, root):
    """The file system fails between the two changes of places: the note has the new text, the other one is in a
    note of its own, and the answer says so."""
    note = note_in(folder(root))
    failing = set()
    answer = replace(exe, note, OLD, {1: moves(note, THEIRS), 1.5: lambda: failing.add(SWAP)}, refused=failing)
    assert answer["status"] == "both", answer
    assert is_stamped(answer, note) and answer["kept"] == str(note.parent / RECOVERED), answer
    holds(note, MINE, THEIRS)


def removed(exe, root):
    """A removed note is not made again; a text that was to be put back over it is."""
    note = note_in(folder(root))
    answer = replace(exe, note, OLD, {1: note.unlink})
    assert answer["status"] == "gone", answer
    holds(note, None)
    note = note_in(folder(root))
    answer = replace(exe, note, OLD, {1: moves(note, THEIRS), 1.5: note.unlink})
    assert answer["status"] == "foreign", answer
    holds(note, THEIRS)


def without_the_swap(exe, root):
    """A file system that cannot change places: the note is moved aside, its name taken only when free. Without
    the renameat2 that takes a free name, a second link takes it."""
    for refused in ({SWAP}, {SWAP, TAKE}):
        note = note_in(folder(root))
        answer = replace(exe, note, OLD, refused=refused)
        assert answer["status"] == "done" and answer["changes"] == "2", answer
        assert is_stamped(answer, note)
        holds(note, MINE)
        for other in (moves, writes):
            note = note_in(folder(root))
            answer = replace(exe, note, OLD, {1: other(note, THEIRS)}, refused=refused)
            assert answer["status"] == "foreign", answer
            holds(note, THEIRS)
        # made while the name was free: what the note held is kept too
        note = note_in(folder(root))
        answer = replace(exe, note, OLD, {2: moves(note, THEIRS)}, refused={SWAP})
        assert answer["status"] == "foreign", answer
        holds(note, THEIRS, OLD)
        note = note_in(folder(root), None)
        answer = replace(exe, note, "-new", refused=refused)
        assert answer["status"] == "done", answer
        holds(note, MINE)
        note = note_in(folder(root), None)
        answer = replace(exe, note, "-new", {1: moves(note, THEIRS)}, refused=refused)
        assert answer["status"] == "foreign", answer
        holds(note, THEIRS)


def without_any_call(exe, root):
    """Nor a second link: the note is moved aside and the new text copied into a new file, made only where there is none."""
    refused = {SWAP, TAKE, LINK}
    note = note_in(folder(root))
    answer = replace(exe, note, OLD, refused=refused)
    assert answer["status"] == "done" and answer["changes"] == "2", answer
    assert is_stamped(answer, note)
    holds(note, MINE)
    note = note_in(folder(root))
    answer = replace(exe, note, OLD, {1: moves(note, THEIRS)}, refused=refused)
    assert answer["status"] == "foreign", answer
    holds(note, THEIRS)
    # after the last refusal, when nothing has the name: the copy leaves what another program made there
    note = note_in(folder(root))
    answer = replace(exe, note, OLD, {4.5: moves(note, THEIRS)}, refused=refused)
    assert answer["status"] == "foreign", answer
    holds(note, THEIRS, OLD)
    note = note_in(folder(root), None)
    answer = replace(exe, note, "-new", refused=refused)
    assert answer["status"] == "done" and answer["changes"] == "1" and is_stamped(answer, note), answer
    holds(note, MINE)
    note = note_in(folder(root), None)
    answer = replace(exe, note, "-new", {3.5: moves(note, THEIRS)}, refused=refused)
    assert answer["status"] == "foreign", answer
    holds(note, THEIRS)


def staged_name(name, number):
    """The name os/beside_names.sats gives the text that waits for the note of that name (bytes)."""
    value = 14695981039346656037
    for byte in name:
        value = (value ^ byte) * 1099511628211 % 2**64
    cut = name[:200].decode(errors="ignore").encode()
    return b".anthracite-staged-%016x-%03d-" % (value, number) + cut + b".tmp"


def left_before(exe, root):
    """The next save writes over nothing a killed one left: another text becomes a note, the note's own goes."""
    note = note_in(folder(root))
    waiting = [note.parent / os.fsdecode(staged_name(note.name.encode(), number)) for number in (0, 1)]
    waiting[0].write_text(THEIRS)
    waiting[1].write_text(OLD)
    answer = replace(exe, note, OLD)
    assert answer["status"] == "done", answer
    names = {p.name: p.read_text() for p in note.parent.iterdir()}
    assert names.pop(note.name) == MINE and names.pop(RECOVERED) == THEIRS, names
    # the second one is not in the way: the opening of the vault takes it away
    assert set(names.values()) <= {OLD}, names
    told = subprocess.run([exe, "-open", str(note.parent)], capture_output=True, text=True, check=True).stdout
    assert "buf_errors=0" in told, told
    left = {p.name: p.read_text() for p in note.parent.iterdir() if p.name.startswith(".")}
    assert not left, left


def longest_name(exe, root):
    """A name of 255 bytes is saved, and what a killed save left of it recovered under a name that fits."""
    place = folder(root)
    note = place / ("ş" * 126 + ".md")
    assert len(note.name.encode()) == 255
    note.write_text(OLD)
    answer = replace(exe, note, OLD)
    assert answer["status"] == "done", answer
    assert {p.name: p.read_text() for p in place.iterdir()} == {note.name: MINE}
    (place / os.fsdecode(staged_name(note.name.encode(), 0))).write_text(THEIRS)
    subprocess.run([exe, "-open", str(place)], capture_output=True, check=True)
    recovered = "ş" * 119 + " (kurtarılan).md"
    assert {p.name: p.read_text() for p in place.iterdir()} == {note.name: MINE, recovered: THEIRS}


def new_note(exe, root):
    """A note that was not there; one another program made meanwhile stays."""
    note = note_in(folder(root), None)
    answer = replace(exe, note, "-new")
    assert answer["status"] == "done" and is_stamped(answer, note), answer
    holds(note, MINE)
    note = note_in(folder(root), None)
    answer = replace(exe, note, "-new", {1: moves(note, THEIRS)})
    assert answer["status"] == "foreign", answer
    holds(note, THEIRS)


def no_room(exe, root):
    """A folder that takes no new file: failed, the note as it was."""
    place = folder(root)
    note = note_in(place)
    place.chmod(0o500)
    try:
        answer = replace(exe, note, OLD)
        assert answer["status"] == "failed", answer
        holds(note, OLD)
    finally:
        place.chmod(0o700)


def main():
    if len(sys.argv) != 2:
        print("usage: verify_note_replace.py <executable>", file=sys.stderr)
        return 2
    if os.geteuid() == 0 or not trace.is_supported(sys.argv[1]):
        print("SKIP needs x86-64 Linux ptrace and a user that is not root")
        return 77
    root = Path(tempfile.mkdtemp(prefix="anthracite-note-replace-"))
    try:
        for case in (nobody_else, before_the_step, after_the_step, before_and_after, not_put_back,
                     removed, without_the_swap, without_any_call, new_note, left_before, longest_name,
                     no_room):
            case(sys.argv[1], root)
            print(f"event=note_replace_contract case={case.__name__} status=ok")
    finally:
        shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
