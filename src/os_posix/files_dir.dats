(* Directories (os/files.sats): opened by a path or by a name in one that is open, read entry by entry, and
   their entries removed by name. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/answers.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/files_c.sats"
staload "os_posix/files_io.sats"
staload "os_posix/files_plan.sats"
#include "foundation/checked_ix.hats"

implement open_dir(path, d) = let
    val () = performance_note(PERF_FS_METADATA, 1)
    val () = d := os_opendir(path)
in
    if d > the_null_ptr then
        DirIsOpen()
    else
        case+ dir_fault(int_word(errno_now)) of
        | NoDirThere() => DirIsAbsent()
        | DirNotGiven() => DirNotOpened(IngressIoFailed())
end

(* No handle: names are paths of their own. *)
fn dir_descriptor(dir: ptr):<> [v:int] int(v) =
    if dir > the_null_ptr then
        int_word(os_dirfd(dir))
    else
        int_word(AT_FDCWD)

(* The listing of an open directory; a descriptor without one is closed. *)
fn listing_of{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> [l:agez] ptr(l) = let
    val listing = os_fdopendir(pf | fd)
in
    if listing > the_null_ptr then let
        prval None_v() = pf
    in
        listing
    end else let
        prval Some_v(held) = pf
        val () = fd_close(held | fd)
    in
        listing
    end
end

fn listing_in(dir: ptr, name: string):<!wrt> [l:agez] ptr(l) = let
    prval opened = unit_v()
    val flags = g0uint_lor(O_DIRECTORY, g0uint_lor(O_NOFOLLOW, O_CLOEXEC))
    val fd = os_openat(opened | dir_descriptor(dir), name, flags)
in
    if fd >= 0 then let
        prval Some_v(held) = opened
    in
        listing_of(held | fd)
    end else let
        prval None_v() = opened
    in
        the_null_ptr
    end
end

implement open_dir_in(dir, name, d) = let
    val () = performance_note(PERF_FS_METADATA, 1)
    val () = d := listing_in(dir, name)
in
    if d > the_null_ptr then
        DirIsOpen()
    else
        DirNotOpened(IngressIoFailed())
end

implement dir_close(d) =
    if d > the_null_ptr then
        (* no action: the listing is gone either way *)
        seen_int(int_word(os_closedir(d)))

implement unlink_in(dir, name) = zero_is_done(int_word(os_unlinkat(dir_descriptor(dir), name, 0)))

implement remove_dir_in(dir, name) =
    zero_is_done(int_word(os_unlinkat(dir_descriptor(dir), name, AT_REMOVEDIR)))

(* The bytes of s from i on into the room bytes at dst, and a NUL: what does not fit is left out. *)
fun name_copied{c:nat | c <= SZ_MAX}{n:nat}{i:nat | i < c; i <= n} .<n-i>. (
    dst: !BufN(c),
    room: int(c),
    s: string(n),
    i: int(i)
):<!wrt> void =
    if i + 1 >= room then
        bufn_set(dst, i, 0)
    else if string_is_atend(s, i2sz(i)) then
        bufn_set(dst, i, 0)
    else let
        val () = bufn_set(dst, i, str_byte(s, i))
    in
        name_copied(dst, room, s, i + 1)
    end

fn entry_taken{c:pos}(record: &DirRecord, name: !BufN(c)):<!wrt> DirNext = let
    val () = name_copied(name, bufn_capacity(name), airlock_string(record.d_name), 0)
in
    entry_told(record.d_type)
end

(* The room is told again by the buffer itself, with its bound. *)
implement dir_next_entry(d, name, _) =
    if d > the_null_ptr then let
        val () = errno_clear()
        prval asked = unit_v()
        val record = os_readdir(asked | d)
    in
        if record > the_null_ptr then let
            prval Some_v(lent) = asked
            prval (at, give_back) = lent
            val told = entry_taken(!record, name)
            prval () = give_back(at)
        in
            told
        end else let
            prval None_v() = asked
        in
            if int_word(errno_now) = 0 then
                DirNextEnd()
            else
                DirNextFailed(IngressIoFailed())
        end
    end else
        (* nothing was opened: there is nothing to read *)
        DirNextEnd()
