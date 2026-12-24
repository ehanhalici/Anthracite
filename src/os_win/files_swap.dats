#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/diag.sats"
staload "os/files.sats"
staload "os_win/handle.sats"
staload "os_win/wide.sats"
staload "os_win/files_c.sats"
staload "os_win/files_io.sats"
staload "os_win/files_names.sats"
staload "os_win/files_swap.sats"
#include "foundation/checked_ix.hats"

(* ---- One file ------------------------------------------------------------------------------ *)

(* Whether the call that failed is worth asking again: a file that is replaced while another program has it
   open is refused as one without the right is. *)
fn may_pass(fault: WinFault):<> bool =
    case+ fault of
    | FaultHeld() => true
    | FaultRefused() => true
    | FaultNothing() => false
    | FaultNoName() => false
    | FaultUnknown() => false
    | FaultOther() => false

fn move_flags(rule: MoveRule):<> uint =
    case+ rule of
    | MoveOver() => g0uint_lor(MOVEFILE_REPLACE_EXISTING, MOVEFILE_WRITE_THROUGH)
    | MoveToFree() => MOVEFILE_WRITE_THROUGH

fun moved_patiently{k:nat | k <= 4} .<k>. (
    from: !Wide,
    to: !Wide,
    flags: uint,
    left: int(k)
):<1> Effected =
    if int_word(os_move_file(wide_ptr(from), wide_ptr(to), flags)) <> 0 then
        EffectDone()
    else if not(may_pass(win_fault(os_last_error()))) then
        EffectFailed(IngressIoFailed())
    else if left > 0 then let
        val () = patience_wait(left)
    in
        moved_patiently(from, to, flags, left - 1)
    end else
        EffectFailed(IngressIoFailed())

implement wide_moved(from, to, rule) = moved_patiently(from, to, move_flags(rule), PATIENCE_STEPS)

implement wide_removed(path) = let
    val way = @{
        access = g0uint_lor(ACCESS_DELETE, FILE_READ_ATTRIBUTES),
        share = share_all(),
        how = OPEN_EXISTING,
        flags = FILE_FLAG_OPEN_REPARSE_POINT
    }: OpenAs
in
    case+ open_wide(path, way) of
    | ~NotOpened(_) => ()
    | ~Opened(held | handle) => effect_free(handle_removed(held | handle, RemovalOfFile()))
end

(* ---- Two files -------------------------------------------------------------------------------- *)

(* Whether anything is at the path; a doubt counts as something. *)
fn is_taken(path: !Wide):<1> bool = let
    val way = @{
        access = FILE_READ_ATTRIBUTES,
        share = share_all(),
        how = OPEN_EXISTING,
        flags = g0uint_lor(FILE_FLAG_BACKUP_SEMANTICS, FILE_FLAG_OPEN_REPARSE_POINT)
    }: OpenAs
in
    case+ open_wide(path, way) of
    | ~Opened(held | handle) => let
            val () = handle_close(held | handle)
        in
            true
        end
    | ~NotOpened(fault) => (
            case+ fault of
            | FaultNothing() => false
            | FaultNoName() => false
            | FaultHeld() => true
            | FaultRefused() => true
            | FaultUnknown() => true
            | FaultOther() => true
        )
end

implement old_put_back(old, a) =
    if is_taken(old) then
        case+ wide_moved(old, a, MoveToFree()) of
        | ~EffectDone() => OldIsBack()
        | ~EffectFailed(_) => OldStays()
    else
        OldIsBack()

(* The file at b takes the name a, and the one that had it the name old; when that fails, a has the file it
   had, or it is at old and SwapBroken tells it. *)
fun replaced_patiently{k:nat | k <= 4} .<k>. (
    a: !Wide,
    b: !Wide,
    old: !Wide,
    left: int(k)
):<1> SwapEnd =
    if int_word(os_replace_file(
        wide_ptr(a),
        wide_ptr(b),
        wide_ptr(old),
        REPLACEFILE_IGNORE_MERGE_ERRORS,
        the_null_ptr,
        the_null_ptr
    ))
        <> 0
    then
        SwapDone()
    else let
        val error = os_last_error()
        val again = (
            if error = ERROR_UNABLE_TO_REMOVE_REPLACED then
                true
            else
                may_pass(win_fault(error))
        ): bool
    in
        case+ old_put_back(old, a) of
        | OldStays() => SwapBroken()
        | OldIsBack() =>
            if not(again) then
                SwapNotDone()
            else if left > 0 then let
                val () = patience_wait(left)
            in
                replaced_patiently(a, b, old, left - 1)
            end else
                SwapNotDone()
    end

(* The new file is at a again and the other at spare: it goes to b. *)
fn spare_put_back(spare: !Wide, b: !Wide):<1> SwapEnd =
    case+ wide_moved(spare, b, MoveToFree()) of
    | ~EffectDone() => SwapNotDone()
    | ~EffectFailed(_) => SwapBroken()

implement swap_finished(a, b, old, spare) =
    case+ wide_moved(old, b, MoveToFree()) of
    | ~EffectDone() => SwapDone()
    | ~EffectFailed(_) => (
            (* b cannot be had (something is there by now): a gets back what it had, and what went to a is offered b
               once more. *)
            case+ replaced_patiently(a, old, spare, PATIENCE_STEPS) of
            | SwapDone() => spare_put_back(spare, b)
            | SwapNotDone() => SwapBroken()
            | SwapBroken() => SwapBroken()
        )

implement wide_swapped(a, b, old, spare) =
    case+ replaced_patiently(a, b, old, PATIENCE_STEPS) of
    | SwapDone() => swap_finished(a, b, old, spare)
    | SwapNotDone() => SwapNotDone()
    | SwapBroken() => SwapBroken()

(* ---- os/files.sats ------------------------------------------------------------------------------- *)

fn moved_at(src: string, dst: string, rule: MoveRule):<1> Effected =
    case+ wide_path(src) of
    | ~WideRefused() => EffectFailed(IngressIoFailed())
    | ~WideReady(from) => (
            case+ wide_path(dst) of
            | ~WideRefused() => let
                    val () = wide_free(from)
                in
                    EffectFailed(IngressIoFailed())
                end
            | ~WideReady(to) => let
                    val moved = wide_moved(from, to, rule)
                    val () = wide_free(from)
                    val () = wide_free(to)
                in
                    moved
                end
        )

(* Windows would put a folder in the place of a file, which would be gone: only what is known to be a file replaces what
   has the name. *)
fn rename_rule(src: string):<1> MoveRule = let
    val found = found_at(src, LinkItself())
in
    if not(found.exists) then
        MoveToFree()
    else if found.directory then
        MoveToFree()
    else
        MoveOver()
end

implement rename_path(src, dst) = moved_at(src, dst, rename_rule(src))

implement rename_new(src, dst) = moved_at(src, dst, MoveToFree())

(* A name beside the file at path where nothing is, of a number from the one given to below stop. *)
fun free_beside{k,s:nat | k < s; s <= 1000} .<s-k>. (
    path: string,
    number: int(k),
    stop: int(s)
):<1> WideRead = let
    val beside = path_beside(path, BesideOld(), number)
    val read = wide_path(buf_cstr(beside))
    val () = buf_free(beside)
in
    case+ read of
    | ~WideRefused() => WideRefused()
    | ~WideReady(w) =>
        if not(is_taken(w)) then
            WideReady(w)
        else let
            val () = wide_free(w)
        in
            if number + 1 < stop then
                free_beside(path, number + 1, stop)
            else
                WideRefused()
        end
end

(* Nothing of a note is lost by a swap that broke off; where it is has to be told. *)
fn broken_told(place: !Wide):<1> void =
    if is_taken(place) then let
        val+ WideOf(units, u) = place
        var text: Buf = buf_make(1)
        (* a path that came from a text of the program is told exactly *)
        val _ = text_of_wide(units, u, text)
        val () = buf_terminate(text)
        val () = log_error("files", "swap_broken_off_and_the_file_is_at", buf_cstr(text))
    in
        buf_free(text)
    end

fn swap_told(ended: SwapEnd, old: !Wide, spare: !Wide):<1> Effected =
    case+ ended of
    | SwapDone() => EffectDone()
    | SwapNotDone() => EffectFailed(IngressIoFailed())
    | SwapBroken() => let
            val () = broken_told(old)
            val () = broken_told(spare)
        in
            EffectFailed(IngressIoFailed())
        end

(* The two names that nobody has yet: the numbers of the one are not those of the other. *)
fn swapped_between(a: string, wa: !Wide, wb: !Wide):<1> Effected =
    case+ free_beside(a, 0, 500) of
    | ~WideRefused() => EffectFailed(IngressIoFailed())
    | ~WideReady(old) => (
            case+ free_beside(a, 500, 1000) of
            | ~WideRefused() => let
                    val () = wide_free(old)
                in
                    EffectFailed(IngressIoFailed())
                end
            | ~WideReady(spare) => let
                    val told = swap_told(wide_swapped(wa, wb, old, spare), old, spare)
                    val () = wide_free(old)
                    val () = wide_free(spare)
                in
                    told
                end
        )

(* ReplaceFileW is made for files: what it does with a folder is not said. *)
fn is_file(path: string):<1> bool = let
    val found = found_at(path, LinkItself())
in
    if found.exists then
        not(found.directory)
    else
        false
end

fn swapped_files(a: string, b: string):<1> Effected =
    case+ wide_path(a) of
    | ~WideRefused() => EffectFailed(IngressIoFailed())
    | ~WideReady(wa) => (
            case+ wide_path(b) of
            | ~WideRefused() => let
                    val () = wide_free(wa)
                in
                    EffectFailed(IngressIoFailed())
                end
            | ~WideReady(wb) => let
                    val swapped = swapped_between(a, wa, wb)
                    val () = wide_free(wa)
                    val () = wide_free(wb)
                in
                    swapped
                end
        )

implement swap_paths(a, b) =
    if not(is_file(a)) then
        EffectFailed(IngressIoFailed())
    else if not(is_file(b)) then
        EffectFailed(IngressIoFailed())
    else
        swapped_files(a, b)
