(* The files a save writes (os/files.sats). A save never touches the file it replaces before the new bytes
   are whole on the disk: they go to a file of their own beside it (files_names.sats path_beside), which takes
   its name in one step (files_swap.sats wide_moved). Whatever step fails, the file at the path is as it was,
   and the one beside it is removed. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/files.sats"
staload "os_win/handle.sats"
staload "os_win/wide.sats"
staload "os_win/files_c.sats"
staload "os_win/files_io.sats"
staload "os_win/files_names.sats"
staload "os_win/files_swap.sats"

(* The file beside is this save's alone while it is written: nobody else may open it. One that an earlier run
   left there is written over. *)
fn new_file():<> OpenAs =
    @{access = GENERIC_WRITE, share = 0u, how = CREATE_ALWAYS, flags = FILE_ATTRIBUTE_NORMAL}

(* The first n bytes of b at path, through the file at temp. *)
fn save_through{c,n:nat | n <= c; n <= SZ_MAX}(
    temp: !Wide,
    path: !Wide,
    b: !BufN(c),
    n: int(n)
):<1> Effected =
    case+ open_wide(temp, new_file()) of
    | ~NotOpened(_) => EffectFailed(IngressIoFailed())
    | ~Opened(held | handle) => let
            val written = handle_write(held | handle, b, n)
        in
            case+ handle_finish(held | handle, written) of
            | ~EffectFailed(e) => let
                    val () = wide_removed(temp)
                in
                    EffectFailed(e)
                end
            | ~EffectDone() => (
                    case+ wide_moved(temp, path, MoveOver()) of
                    | ~EffectDone() => EffectDone()
                    | ~EffectFailed(e) => let
                            val () = wide_removed(temp)
                        in
                            EffectFailed(e)
                        end
                )
        end

fn save_beside{c,n:nat | n <= c; n <= SZ_MAX}(
    path: string,
    b: !BufN(c),
    n: int(n)
):<1> Effected = let
    val temp = path_beside(path, BesideNew(), 0)
    val temp_read = wide_path(buf_cstr(temp))
    val () = buf_free(temp)
in
    case+ temp_read of
    | ~WideRefused() => EffectFailed(IngressIoFailed())
    | ~WideReady(from) => (
            case+ wide_path(path) of
            | ~WideRefused() => let
                    val () = wide_free(from)
                in
                    EffectFailed(IngressIoFailed())
                end
            | ~WideReady(to) => let
                    val saved = save_through(from, to, b, n)
                    val () = wide_free(from)
                    val () = wide_free(to)
                in
                    saved
                end
        )
end

fn save_whole{c,n:nat | n <= c; n <= SZ_MAX}(
    path: string,
    b: !BufN(c),
    n: int(n)
):<1> Effected = let
    val () = performance_note(PERF_FILE_WRITES, 1)
    val () = performance_note(PERF_WRITE_BYTES, n)
in
    save_beside(path, b, n)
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
