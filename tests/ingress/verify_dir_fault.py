"""A directory whose listing fails part way (EIO), read by everything that lists directories.

The runner is traced (ptrace): the directories named FAULTY answer some getdents64 calls as they
are and EIO to the ones after them, as a broken disk or a lost network share does. One call gives
at most 32 KiB of entries, so a directory of many long names fails with a part of them read. Every
case works under one mkdtemp root, with the failure and without.
usage: verify_dir_fault.py <dir_fault_contracts> <copy_tree_contracts> <remove_tree_contracts>
"""
import ctypes
import errno
import os
import platform
import shutil
import signal
import subprocess
import sys
import tempfile
from pathlib import Path

FAULTY = "arızalı"
# More long names than one getdents64 call gives.
MANY = 300
REJECTED = "event=ingress kind={} status=rejected reason=io_failed fallback={}"
READER, COPIER, REMOVER = range(3)

# sys/ptrace.h and the x86-64 struct user_regs_struct (27 words).
TRACEME, GETREGS, SETREGS, SYSCALL, SETOPTIONS = 0, 12, 13, 24, 0x4200
TRACESYSGOOD, EXITKILL = 0x1, 0x100000
Registers = ctypes.c_ulonglong * 27
RAX, RDI, ORIG_RAX = 10, 14, 15
GETDENTS64 = 217
LIBC = ctypes.CDLL(None, use_errno=True)
LIBC.ptrace.argtypes = [ctypes.c_long, ctypes.c_long, ctypes.c_void_p, ctypes.c_void_p]
LIBC.ptrace.restype = ctypes.c_long


def ptrace(request, pid, data=None):
    if LIBC.ptrace(request, pid, None, data) == -1:
        raise OSError(ctypes.get_errno(), f"ptrace request {request}")


def fail_listings(pid, under, answered):
    """Runs the stopped process pid to its end and returns its exit code and the number of calls
    failed. A FAULTY directory in or below under answers its first calls (answered of them)."""
    calls, failed, inside, passed = {}, 0, False, 0
    regs = Registers()
    os.waitpid(pid, 0)
    ptrace(SETOPTIONS, pid, TRACESYSGOOD | EXITKILL)
    while True:
        ptrace(SYSCALL, pid, passed)
        _, status = os.waitpid(pid, 0)
        if not os.WIFSTOPPED(status):
            return os.waitstatus_to_exitcode(status), failed
        stop = os.WSTOPSIG(status)
        passed = 0 if stop == signal.SIGTRAP | 0x80 else stop
        if passed:
            continue
        inside = not inside
        if inside:
            continue
        ptrace(GETREGS, pid, ctypes.byref(regs))
        if regs[ORIG_RAX] != GETDENTS64:
            continue
        path = Path(os.readlink(f"/proc/{pid}/fd/{regs[RDI]}"))
        if path.name != FAULTY or not path.is_relative_to(under):
            continue
        calls[path] = calls.get(path, 0) + 1
        if calls[path] > answered:
            regs[RAX] = (1 << 64) - errno.EIO
            ptrace(SETREGS, pid, ctypes.byref(regs))
            failed += 1


def run(exes, which, args, answered=None):
    """The lines a runner prints, its Buf balance checked. answered: how many calls a FAULTY
    directory answers before it fails (None: it never fails). It fails only in or below the first
    path of args: a copy's source, not what the copy makes."""
    command = [exes[which], *map(str, args)]
    with tempfile.TemporaryFile("w+") as out:
        if answered is None:
            code = subprocess.run(command, stdout=out, timeout=30).returncode
        else:
            under = next(a for a in args if isinstance(a, Path))
            traced = subprocess.Popen(command, stdout=out, preexec_fn=lambda: ptrace(TRACEME, 0))
            code, failed = fail_listings(traced.pid, under, answered)
            traced.returncode = code
            assert failed > 0, f"no listing failed: {command}"
        out.seek(0)
        text = out.read()
    assert code == 0, f"exit {code}: {text}"
    *lines, balance = text.splitlines()
    assert balance.endswith(" buf_errors=0"), text
    return lines


def filled(path, count=5):
    path.mkdir(parents=True)
    for i in range(count):
        (path / f"{i:03}{'n' * 200}.md").write_text(str(i))
    return path


def expect(got, want):
    assert got == want, f"\n  got  {got[:6]}\n  want {want[:6]}"


def copy_is_undone(exes, root):
    """A copy whose source cannot be listed to its end fails and leaves nothing, whether none, a
    part or all of the entries were read; so does one whose subdirectory cannot."""
    failed = [REJECTED.format("copy_tree", "not_copied"),
              "event=copy_tree status=failed reason=io_failed"]
    dst = root / "kopya"
    for name, count in (("az", 5), ("çok", MANY)):
        parent = filled(root / name)
        inner = filled(parent / FAULTY, count)
        for src in (inner, parent):
            for answered in (0, 1):
                expect(run(exes, COPIER, [src, dst], answered), failed)
                assert not os.path.lexists(dst), "the copy stays"
            expect(run(exes, COPIER, [src, dst]), ["event=copy_tree status=done"])
            assert len(list(dst.rglob("*"))) == len(list(src.rglob("*")))
            shutil.rmtree(dst)


def removal_tells_what_stays(exes, root):
    """A directory not listed to its end stays with what was not met, and the removal says failed;
    one that was empty by then goes, and the removal says done."""
    cut = REJECTED.format("remove_tree", "dir_listing_cut")
    done = "event=remove_tree status=done"
    tree = filled(root / "silinecek")
    inner = filled(tree / FAULTY, MANY)
    expect(run(exes, REMOVER, [tree], 1), [cut, "event=remove_tree status=failed reason=io_failed"])
    assert 0 < len(list(inner.iterdir())) < MANY
    assert [p.name for p in tree.iterdir()] == [FAULTY], "the walk did not go on"
    expect(run(exes, REMOVER, [tree]), [done])
    assert not tree.exists()
    filled(filled(tree) / FAULTY)
    expect(run(exes, REMOVER, [tree], 1), [cut, done])
    assert not tree.exists()


def listings_are_told(exes, root):
    """The entries read before the failure are still used, and the cut is logged once."""
    path = filled(root / FAULTY, MANY)
    cut = REJECTED.format("dir", "dir_listing_cut")
    for what in ("list", "stamped"):
        whole = run(exes, READER, [what, path, ""])
        expect(sorted(whole), sorted(f"entry={p.name}" for p in path.iterdir()))
        expect(run(exes, READER, [what, path, ""], 0), [cut])
        part = run(exes, READER, [what, path, ""], 1)
        assert 1 < len(part) < MANY, len(part)
        expect(part, [cut, *whole[:len(part) - 1]])


def link_search_is_told(exes, root):
    """The search below the vault goes on with what a directory gave before its listing failed; the
    cut is logged once per link, however many directories failed."""
    vault = root / "kasa"
    filled(vault / "b" / FAULTY)
    filled(vault / FAULTY / "c")
    (vault / FAULTY / "c" / "aranan.md").write_text("bulundu")
    cut = REJECTED.format("vault_search", "dir_listing_cut")
    found, none = f"resolved={vault}/{FAULTY}/c/aranan.md", f"resolved={vault}/yok"
    expect(run(exes, READER, ["resolve", vault, "aranan"]), [found])
    expect(run(exes, READER, ["resolve", vault, "aranan"], 1), [cut, found])
    expect(run(exes, READER, ["resolve", vault, "yok"]), [none])
    expect(run(exes, READER, ["resolve", vault, "yok"], 0), [cut, none])


def watcher_is_not_complete(exes, root):
    """A subdirectory the walk did not meet is not watched, so the watcher may not claim that it
    tells of every change."""
    tree = root / "izlenen"
    filled(tree / "a")
    (tree / FAULTY / "alt").mkdir(parents=True)
    expect(run(exes, READER, ["watch", tree, ""]), ["complete=true"])
    expect(run(exes, READER, ["watch", tree, ""], 0),
           [REJECTED.format("watch", "watch_incomplete"), "complete=false"])


def main():
    if len(sys.argv) != 4:
        print("usage: verify_dir_fault.py <reader> <copier> <remover>", file=sys.stderr)
        return 2
    if platform.machine() != "x86_64":
        print("SKIP the registers of the traced process are those of x86-64")
        return 77
    root = Path(tempfile.mkdtemp(prefix="anthracite-dir-fault-")).resolve()
    failures = 0
    try:
        for case in (copy_is_undone, removal_tells_what_stays, listings_are_told,
                     link_search_is_told, watcher_is_not_complete):
            place = root / case.__name__
            place.mkdir()
            try:
                case(sys.argv[1:], place)
                print(f"event=dir_fault_contract case={case.__name__} status=ok")
            except AssertionError as e:
                failures += 1
                print(f"event=dir_fault_contract case={case.__name__} status=failed {e}")
    finally:
        shutil.rmtree(root)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
