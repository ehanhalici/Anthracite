"""A directory that cannot be opened, or whose listing fails part way (EIO), read by everything
that lists directories.

The runner is traced (ptrace): the directories named FAULTY answer some getdents64 calls as they
are and EIO to the ones after them, as a broken disk or a lost network share does; or the openat of
them is not made and answers an errno. One call gives at most 32 KiB of entries, so a directory of
many long names fails with a part of them read. Every case works under one mkdtemp root, with the
failure and without.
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
TOO_LARGE = "event=ingress kind={} status=rejected reason=too_large fallback={}"
# watch.dats watches this many directories, and reads ENTRIES_MAX entries of one ("." and ".." among
# them, os/fs_buf.sats DIR_ENTRIES_MAX).
WATCH_LIMIT = 20000
ENTRIES_MAX = 1000000
READER, COPIER, REMOVER = range(3)

# sys/ptrace.h and the x86-64 struct user_regs_struct (27 words).
TRACEME, GETREGS, SETREGS, SYSCALL, SETOPTIONS = 0, 12, 13, 24, 0x4200
TRACESYSGOOD, EXITKILL = 0x1, 0x100000
Registers = ctypes.c_ulonglong * 27
RAX, RSI, RDI, ORIG_RAX = 10, 13, 14, 15
GETDENTS64, OPENAT = 217, 257
# What opening a directory that is there may answer: no right to it, a broken disk, no descriptor.
REFUSALS = (errno.EACCES, errno.EIO, errno.EMFILE)
LIBC = ctypes.CDLL(None, use_errno=True)
LIBC.ptrace.argtypes = [ctypes.c_long, ctypes.c_long, ctypes.c_void_p, ctypes.c_void_p]
LIBC.ptrace.restype = ctypes.c_long


def ptrace(request, pid, data=None):
    if LIBC.ptrace(request, pid, None, data) == -1:
        raise OSError(ctypes.get_errno(), f"ptrace request {request}")


def path_argument(pid, address):
    """The C string at address in the memory of pid."""
    with open(f"/proc/{pid}/mem", "rb", 0) as memory:
        memory.seek(address)
        return Path(os.fsdecode(memory.read(4096).split(b"\0")[0]))


def fail_calls(pid, under, answered, refusal, listed, switch):
    """Runs the stopped process pid to its end and returns its exit code and the number of calls
    failed. A FAULTY directory in or below under does not open (refusal: the errno), or, when
    refusal is None, answers its first listing calls (answered of them), or, when listed is given,
    tells its entries that many times: they fit one call, and the call that would tell the end
    answers the length of that one again, whose entries still stand in the reader's buffer. With a
    switch (a path) this is so only while the switch is there."""
    calls, failed, inside, passed = {}, 0, False, 0
    refused = False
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
        ptrace(GETREGS, pid, ctypes.byref(regs))
        if switch is not None and not refused and not switch.exists():
            continue
        if refusal is not None:
            if inside and regs[ORIG_RAX] == OPENAT:
                path = path_argument(pid, regs[RSI])
                refused = path.name == FAULTY and path.is_relative_to(under)
                if refused:
                    regs[ORIG_RAX] = (1 << 64) - 1
                    ptrace(SETREGS, pid, ctypes.byref(regs))
            elif not inside and refused:
                regs[RAX] = (1 << 64) - refusal
                ptrace(SETREGS, pid, ctypes.byref(regs))
                refused = False
                failed += 1
            continue
        if inside or regs[ORIG_RAX] != GETDENTS64:
            continue
        path = Path(os.readlink(f"/proc/{pid}/fd/{regs[RDI]}"))
        if path.name != FAULTY or not path.is_relative_to(under):
            continue
        calls[path] = calls.get(path, 0) + 1
        if listed is not None:
            if calls[path] == 1:
                length = regs[RAX]
            elif calls[path] <= listed:
                assert regs[RAX] == 0, "the entries do not fit one call"
                regs[RAX] = length
                ptrace(SETREGS, pid, ctypes.byref(regs))
                failed += 1
            continue
        if calls[path] > answered:
            regs[RAX] = (1 << 64) - errno.EIO
            ptrace(SETREGS, pid, ctypes.byref(regs))
            failed += 1


def run(exes, which, args, answered=None, refusal=None, listed=None, switch=None):
    """The lines a runner prints, its Buf balance checked. answered: how many calls a FAULTY
    directory answers before it fails; refusal: the errno opening it answers; listed: how many
    times it tells its entries (all None: it never fails). It fails only in or below the first path
    of args: a copy's source, not what the copy makes. switch: a path that must be there for it to
    fail."""
    command = [exes[which], *map(str, args)]
    with tempfile.TemporaryFile("w+") as out:
        if answered is None and refusal is None and listed is None:
            code = subprocess.run(command, stdout=out, timeout=30).returncode
        else:
            under = next(a for a in args if isinstance(a, Path))
            traced = subprocess.Popen(command, stdout=out, preexec_fn=lambda: ptrace(TRACEME, 0))
            code, failed = fail_calls(traced.pid, under, answered, refusal, listed, switch)
            traced.returncode = code
            assert failed > 0, f"no call failed: {command}"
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
    cut is logged once per link, however many directories failed. What is not found then may be there:
    no path is given for it."""
    vault = root / "kasa"
    filled(vault / "b" / FAULTY)
    filled(vault / FAULTY / "c")
    (vault / FAULTY / "c" / "aranan.md").write_text("bulundu")
    cut = REJECTED.format("vault_search", "dir_listing_cut")
    found, none = f"resolved={vault}/{FAULTY}/c/aranan.md", f"resolved={vault}/yok"
    expect(run(exes, READER, ["resolve", vault, "aranan"]), [found])
    expect(run(exes, READER, ["resolve", vault, "aranan"], 1), [cut, found])
    expect(run(exes, READER, ["resolve", vault, "yok"]), [none])
    expect(run(exes, READER, ["resolve", vault, "yok"], 0), [cut, "untold="])


def watcher_is_not_complete(exes, root):
    """A subdirectory the walk did not meet is not watched, so the watcher may not claim that it
    tells of every change."""
    tree = root / "izlenen"
    filled(tree / "a")
    (tree / FAULTY / "alt").mkdir(parents=True)
    expect(run(exes, READER, ["watch", tree, ""]), ["complete=true"])
    expect(run(exes, READER, ["watch", tree, ""], 0),
           [REJECTED.format("watch", "watch_incomplete"), "complete=false"])


def watcher_limit_is_told(exes, root):
    """The watcher watches WATCH_LIMIT directories; those after them are not watched, told once however
    many they are. The files of a directory do not count: one with more of them than that is whole."""
    tree = root / "izlenen"
    crowd = tree / "kalabalık"
    crowd.mkdir(parents=True)
    for i in range(WATCH_LIMIT + 1):
        (crowd / f"{i}").touch()
    expect(run(exes, READER, ["watch", tree, ""]), ["complete=true"])
    many = tree / "klasörler"
    # the root, the two directories in it, and these
    for i in range(WATCH_LIMIT - 3):
        (many / f"{i}").mkdir(parents=True)
    expect(run(exes, READER, ["watch", tree, ""]), ["complete=true"])
    cut = [TOO_LARGE.format("watch", "watch_incomplete"), "complete=false"]
    (many / "fazla").mkdir()
    expect(run(exes, READER, ["watch", tree, ""]), cut)
    for i in range(20):
        (many / f"fazla{i}" / "alt").mkdir(parents=True)
    expect(run(exes, READER, ["watch", tree, ""]), cut)


def long_listing_is_told(exes, root):
    """A directory with more entries than a walk reads is cut, logged once; one that ends at the limit
    is whole."""
    tree = root / "izlenen"
    faulty = tree / FAULTY
    faulty.mkdir(parents=True)
    for i in range(998):
        (faulty / f"{i}").touch()
    times = ENTRIES_MAX // 1000
    cut = TOO_LARGE.format("watch", "watch_incomplete")
    expect(run(exes, READER, ["watch", tree, ""], listed=times), ["complete=true"])
    expect(run(exes, READER, ["watch", tree, ""], listed=times + 1), [cut, "complete=false"])


def many_subdirs_are_searched(exes, root):
    """Every subdirectory of a directory is searched, however many there are: a note in the last one
    listed is found, and a search that finds none has seen them all."""
    vault = root / "kasa"
    for i in range(MANY):
        (vault / f"{i:03}").mkdir(parents=True)
    last = [e.name for e in os.scandir(vault)][-1]
    (vault / last / "aranan.md").write_text("bulundu")
    expect(run(exes, READER, ["resolve", vault, "aranan"]), [f"resolved={vault}/{last}/aranan.md"])
    expect(run(exes, READER, ["resolve", vault, "yok"]), [f"resolved={vault}/yok"])


def deep_search_is_told(exes, root):
    """Twelve levels below the vault are searched; a directory below them is not, and the search is
    then cut: what it does not find may be there."""
    vault = root / "kasa"
    twelfth = vault.joinpath(*["d"] * 12)
    twelfth.mkdir(parents=True)
    (twelfth / "aranan.md").write_text("bulundu")
    cut = TOO_LARGE.format("vault_search", "dir_listing_cut")
    expect(run(exes, READER, ["resolve", vault, "aranan"]), [f"resolved={twelfth}/aranan.md"])
    expect(run(exes, READER, ["resolve", vault, "yok"]), [f"resolved={vault}/yok"])
    (twelfth / "d").mkdir()
    (twelfth / "d" / "derin.md").write_text("bulunmaz")
    expect(run(exes, READER, ["resolve", vault, "aranan"]), [f"resolved={twelfth}/aranan.md"])
    expect(run(exes, READER, ["resolve", vault, "derin"]), [cut, "untold="])


def refused_is_not_missing(exes, root):
    """A directory that is there and cannot be opened is told with the reason, logged once; one that
    is not there, or is a file, stays a missing one, with no line."""
    path = filled(root / FAULTY)
    file = path / "dosya"
    file.write_text("")
    refused = [REJECTED.format("dir", "dir_not_listed"),
               "event=dir_fault status=refused reason=io_failed"]
    missing = ["event=dir_fault status=missing"]
    for what in ("list", "stamped"):
        for refusal in REFUSALS:
            expect(run(exes, READER, [what, path, ""], refusal=refusal), refused)
        for refusal in (errno.ENOENT, errno.ENOTDIR):
            expect(run(exes, READER, [what, path, ""], refusal=refusal), missing)
        expect(run(exes, READER, [what, root / "yok", ""]), missing)
        expect(run(exes, READER, [what, file, ""]), missing)
        if os.geteuid() != 0:
            path.chmod(0)
            try:
                expect(run(exes, READER, [what, path, ""]), refused)
                expect(run(exes, READER, [what, path / "alt", ""]), refused)
            finally:
                path.chmod(0o700)


def refused_is_not_searched(exes, root):
    """The search below the vault goes on past a directory that cannot be opened, and is cut."""
    vault = root / "kasa"
    filled(vault / FAULTY)
    (vault / "c").mkdir()
    (vault / "c" / "aranan.md").write_text("bulundu")
    cut = REJECTED.format("vault_search", "dir_listing_cut")
    found, none = f"resolved={vault}/c/aranan.md", f"resolved={vault}/yok"
    for refusal in REFUSALS:
        expect(run(exes, READER, ["resolve", vault, "yok"], refusal=refusal), [cut, "untold="])
    expect(run(exes, READER, ["resolve", vault, "aranan"]), [found])
    expect(run(exes, READER, ["resolve", vault, "yok"]), [none])
    gone = root / "kasa-yok"
    expect(run(exes, READER, ["resolve", gone, "yok"]), [f"resolved={gone}/yok"])


def frames_log_a_cut_once(exes, root):
    """While the watcher is not complete every frame asks its links again: the cut of one link is
    one line, not one a frame."""
    vault = root / "kasa"
    filled(vault / FAULTY)
    (vault / FAULTY / "aranan.md").write_text("bulundu")
    cut = REJECTED.format("vault_search", "dir_listing_cut")
    found, none = f"resolved={vault}/{FAULTY}/aranan.md", f"resolved={vault}/yok"
    expect(run(exes, READER, ["frames", vault, "aranan"]), [found])
    expect(run(exes, READER, ["frames", vault, "yok"]), [none])
    expect(run(exes, READER, ["frames", vault, "yok"], refusal=errno.EACCES), [cut, "untold="])
    expect(run(exes, READER, ["frames", vault, "yok"], 0), [cut, "untold="])


def refused_is_not_watched(exes, root):
    """What is below a directory that cannot be opened is not watched: the watcher may not claim to
    be complete. A tree that is not there is logged as before."""
    tree = root / "izlenen"
    filled(tree / "a")
    filled(tree / FAULTY)
    cut = REJECTED.format("watch", "watch_incomplete")
    expect(run(exes, READER, ["watch", tree, ""]), ["complete=true"])
    for refusal in REFUSALS:
        expect(run(exes, READER, ["watch", tree, ""], refusal=refusal), [cut, "complete=false"])
    gone = root / "yok"
    expect(run(exes, READER, ["watch", gone, ""]),
           [f"event=watch status=failed path={gone}", "complete=false"])
    if os.geteuid() != 0:
        # inotify needs the right to read the directory too
        (tree / FAULTY).chmod(0)
        try:
            expect(run(exes, READER, ["watch", tree, ""]),
                   [f"event=watch status=failed path={tree / FAULTY}", cut, "complete=false"])
        finally:
            (tree / FAULTY).chmod(0o700)


def refused_copy_and_removal_tell(exes, root):
    """A copy of a source that cannot be opened is undone; a removal leaves a directory it cannot
    open and that is not empty, and says failed."""
    src, dst = root / "kaynak", root / "kopya"
    filled(filled(src) / FAULTY)
    failed = "event=copy_tree status=failed reason={}"
    for source in (src, src / FAULTY):
        expect(run(exes, COPIER, [source, dst], refusal=errno.EACCES),
               [REJECTED.format("copy_tree", "not_copied"), failed.format("io_failed")])
        assert not os.path.lexists(dst), "the copy stays"
    missing = REJECTED.format("copy_tree", "not_copied").replace("io_failed", "missing")
    expect(run(exes, COPIER, [root / "yok", dst]), [missing, failed.format("missing")])
    assert not os.path.lexists(dst), "the copy stays"
    expect(run(exes, REMOVER, [src], refusal=errno.EACCES),
           ["event=remove_tree status=failed reason=io_failed"])
    assert [p.name for p in src.iterdir()] == [FAULTY], "the walk did not go on"
    shutil.rmtree(src)
    (src / FAULTY).mkdir(parents=True)
    expect(run(exes, REMOVER, [src], refusal=errno.EACCES), ["event=remove_tree status=done"])
    assert not src.exists()


def catalog_is_cut(exes, root):
    """The search catalog keeps the notes a directory told of before its listing failed, and knows it
    is not whole; so when a directory cannot be opened. A directory that is not there hides nothing."""
    vault = root / "kasa"
    filled(vault / "a", 3)
    filled(vault / FAULTY, MANY)
    listing = REJECTED.format("dir", "dir_listing_cut")
    refused = REJECTED.format("dir", "dir_not_listed")
    expect(run(exes, READER, ["catalog", vault, ""]), [f"notes={MANY + 3} cut=false"])
    expect(run(exes, READER, ["catalog", vault, ""], 0), [listing, "notes=3 cut=true"])
    line, told = run(exes, READER, ["catalog", vault, ""], 1)
    assert line == listing and told.endswith(" cut=true"), (line, told)
    assert 3 < int(told.split()[0].removeprefix("notes=")) < MANY + 3, told
    for refusal in REFUSALS:
        expect(run(exes, READER, ["catalog", vault, ""], refusal=refusal),
               [refused, "notes=3 cut=true"])
    expect(run(exes, READER, ["catalog", vault, ""], refusal=errno.ENOENT), ["notes=3 cut=false"])
    expect(run(exes, READER, ["catalog", root / "yok", ""]), ["notes=0 cut=false"])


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
                     link_search_is_told, watcher_is_not_complete, refused_is_not_missing,
                     refused_is_not_searched, frames_log_a_cut_once, refused_is_not_watched,
                     refused_copy_and_removal_tell, catalog_is_cut, watcher_limit_is_told,
                     long_listing_is_told, many_subdirs_are_searched, deep_search_is_told):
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
