"""The replacement of a note (NeedReplace) while another program writes, moves or removes it.

The runner is traced (ptrace) and stopped at the calls that give its new text the note's name; the
other program's step is made there, so every order of the two is tried and none is left to time.
Whatever the order, a text the runner did not know of is never lost.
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


def replace(exe, note, was, steps=None, refused=False):
    """Runs the runner; returns its answer as a dict. steps[n] is called before the nth change of names
    (renameat2) when n is a whole number, after it when it is n + 0.5. refused: the file system knows
    no such call."""
    steps = dict(steps or {})
    process = trace.start([exe, str(note), was, MINE], stdout=subprocess.PIPE, text=True)
    count = 0

    def visit(regs, entering):
        nonlocal count
        if entering and regs[trace.ORIG_RAX] == trace.RENAMEAT2:
            count += 1
            steps.pop(count, lambda: None)()
            visit.inside = True
            if refused:
                trace.skip_call(regs)
            return refused
        if entering or not visit.inside:
            return False
        visit.inside = False
        if refused:
            trace.answer_error(regs, errno.EINVAL)
        steps.pop(count + 0.5, lambda: None)()
        return refused

    visit.inside = False
    code = trace.follow(process, visit)
    out = process.stdout.read()
    assert code == 0, f"exit {code}: {out}"
    assert not steps, f"steps not reached: {sorted(steps)} of {count} calls\n{out}"
    lines = [line for line in out.splitlines() if line.startswith("event=note_replace")]
    assert len(lines) == 2 and lines[1] == "event=note_replace buf_errors=0", out
    return dict(word.split("=", 1) for word in lines[0].split())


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


def holds(note, text):
    """The note holds text (None: there is none) and nothing is left beside it."""
    names = [p.name for p in note.parent.iterdir()]
    assert names == ([] if text is None else [note.name]), names
    assert text is None or note.read_text() == text, f"{note.read_text()!r}, not {text!r}"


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
    """A second file of the other program while its first is put back: the newer one stays."""
    for at in (1.5, 2):
        note = note_in(folder(root))
        answer = replace(exe, note, OLD, {1: moves(note, THEIRS), at: moves(note, NEWER)})
        assert answer["status"] == "foreign", answer
        holds(note, NEWER)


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


def without_the_call(exe, root):
    """A file system that cannot change places: compared again, then renamed."""
    note = note_in(folder(root))
    answer = replace(exe, note, OLD, refused=True)
    assert answer["status"] == "done" and answer["changes"] == "1", answer
    assert is_stamped(answer, note)
    holds(note, MINE)
    note = note_in(folder(root))
    answer = replace(exe, note, OLD, {1: moves(note, THEIRS)}, refused=True)
    assert answer["status"] == "foreign", answer
    holds(note, THEIRS)
    note = note_in(folder(root), None)
    answer = replace(exe, note, "-new", refused=True)
    assert answer["status"] == "done", answer
    holds(note, MINE)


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
    if os.geteuid() == 0 or not trace.is_supported():
        print("SKIP needs x86-64 Linux ptrace and a user that is not root")
        return 77
    root = Path(tempfile.mkdtemp(prefix="anthracite-note-replace-"))
    try:
        for case in (nobody_else, before_the_step, after_the_step, before_and_after, removed,
                     without_the_call, new_note, no_room):
            case(sys.argv[1], root)
            print(f"event=note_replace_contract case={case.__name__} status=ok")
    finally:
        shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
