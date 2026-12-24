(* The files a save writes (os/files.sats). A save never touches the file it replaces before the new bytes
   are whole on the disk: they go to a file of their own beside it (temp_path_of), which takes its name in
   one step. Whatever step fails, the file at the path is as it was, and the one beside it is removed. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/answers.sats"
staload "os/files.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/files_c.sats"
staload "os_posix/files_io.sats"
staload "os_posix/files_plan.sats"
#include "foundation/checked_ix.hats"

(* rw-r--r-- *)
macdef SAVED_FILE_MODE = 0644

(* A save that failed for e: what it wrote at temp goes. *)
fn save_undone(temp: string, e: IngressError):<!wrt> Effected = let
    (* no action: one that stays is written over by the next save *)
    val () = seen_int(int_word(os_unlink(temp)))
in
    EffectFailed(e)
end

(* The first n bytes of b at path, through the file temp. *)
fn save_through{c,n:nat | n <= c; n <= SZ_MAX}(
    temp: string,
    path: string,
    b: !BufN(c),
    n: int(n)
):<!ntm,!ref,!wrt> Effected = let
    prval opened = unit_v()
    val flags = g0uint_lor(O_WRONLY, g0uint_lor(O_CREAT, O_TRUNC))
    val fd = os_open_made(opened | temp, flags, i2u(SAVED_FILE_MODE))
in
    if fd >= 0 then let
        prval Some_v(held) = opened
        val written = fd_write(held | fd, b, n)
    in
        case+ fd_finish(held | fd, written) of
        | ~EffectFailed(e) => save_undone(temp, e)
        | ~EffectDone() => (
                case+ zero_is_done(int_word(os_rename(temp, path))) of
                | ~EffectDone() => EffectDone()
                | ~EffectFailed(e) => save_undone(temp, e)
            )
    end else let
        prval None_v() = opened
    in
        EffectFailed(IngressIoFailed())
    end
end

fn save_whole{c,n:nat | n <= c; n <= SZ_MAX}(
    path: string,
    b: !BufN(c),
    n: int(n)
):<1> Effected = let
    val () = performance_note(PERF_FILE_WRITES, 1)
    val () = performance_note(PERF_WRITE_BYTES, n)
in
    case+ temp_path_of(path) of
    | ~TempPathTooLong() => EffectFailed(IngressIoFailed())
    | ~TempPathOf(temp) => let
            val saved = save_through(buf_cstr(temp), path, b, n)
            val () = buf_free(temp)
        in
            saved
        end
end

implement write_file(path, b) = let
    val () = buf_index_borrow(b)
    val saved = save_whole(path, b, bufn_len(b))
    val () = buf_unindex_borrow(b)
in
    saved
end

implement create_empty_file(path) = let
    val none = bufn_make(1)
    val saved = save_whole(path, none, 0)
    val () = bufn_free(none)
in
    saved
end

(* The two words of fs_write_buf, whose face has no place for a reason. *)
macdef BYTES_WRITTEN = 1
macdef BYTES_NOT_WRITTEN = 0

fn write_word(saved: Effected):<> [r:nat | r <= 1] int(r) =
    case+ saved of
    | ~EffectDone() => BYTES_WRITTEN
    | ~EffectFailed(_) => BYTES_NOT_WRITTEN

(* n is the caller's word: a buffer that has no n bytes is not read past its end. *)
fn save_counted{c,n:nat}(path: string, b: !BufN(c), n: int(n)):<1> Effected = let
    val room = bufn_capacity(b)
in
    if n <= room then
        save_whole(path, b, n)
    else
        EffectFailed(IngressOutOfRange())
end

implement fs_write_buf(path, b, n) = let
    val () = buf_index_borrow(b)
    val saved = save_counted(path, b, n)
    val () = buf_unindex_borrow(b)
in
    write_word(saved)
end
