(* The copy of a file (os/files.sats copy_file): of a regular file alone, a symbolic link is none, to a
   path where nothing is yet. A copy that is not whole on the disk is removed. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/files.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/files_c.sats"
staload "os_posix/files_io.sats"
staload "os_posix/files_plan.sats"
#include "foundation/checked_ix.hats"

#define COPY_BLOCK_BYTES 4096

(* The blocks of one copy, 4 TiB of them: a file that grows as it is read has no end of its own. *)
#define COPY_BLOCKS_MAX 1073741824

(* The bytes of one file from where it stands to its end into the other, a block at a time. *)
fun copy_blocks{f,t:nat}{l:addr}{b:nat} .<b>. (
    reading: !FdHeld(f), writing: !FdHeld(t), at: !array_v(byte, l, COPY_BLOCK_BYTES) |
    from: int(f),
    to: int(t),
    block: ptr(l),
    left: Budget(b)
):<!ntm,!ref,!wrt> Effected =
    case+ budget_check(left) of
    | BudgetExhausted() => EffectFailed(IngressTooLarge())
    | BudgetLeft() => let
            val got = fd_read_array(reading, at | from, block, COPY_BLOCK_BYTES)
        in
            if got = 0 then
                EffectDone()
            else if got < 0 then
                EffectFailed(IngressIoFailed())
            else if got > COPY_BLOCK_BYTES then
                EffectFailed(IngressIoFailed())
            else
                case+ fd_write_array(writing, at | to, block, got) of
                | ~EffectDone() =>
                    copy_blocks(reading, writing, at | from, to, block, budget_spend(left))
                | ~EffectFailed(e) => EffectFailed(e)
        end

(* What is left of the open file from into a new file at dst. *)
fn copy_to_new{f:nat}(
    reading: !FdHeld(f) | from: int(f),
    dst: string,
    mode: uint
):<!ntm,!ref,!wrt> Effected = let
    prval opened = unit_v()
    val flags = g0uint_lor(O_WRONLY, g0uint_lor(O_CREAT, O_EXCL))
    val to = os_open_made(opened | dst, flags, mode)
in
    if to >= 0 then let
        prval Some_v(writing) = opened
        var block = @[byte][COPY_BLOCK_BYTES] (byte_of_int(0))
        val left = budget_make(COPY_BLOCKS_MAX)
        val written = copy_blocks(reading, writing, view@(block) | from, to, addr@(block), left)
    in
        case+ fd_finish(writing | to, written) of
        | ~EffectDone() => EffectDone()
        | ~EffectFailed(e) => let
                (* no action: the failure told is the copy's *)
                val () = seen_int(int_word(os_unlink(dst)))
            in
                EffectFailed(e)
            end
    end else let
        prval None_v() = opened
    in
        EffectFailed(IngressIoFailed())
    end
end

fn copy_regular(src: string, dst: string, mode: uint):<!ntm,!ref,!wrt> Effected = let
    prval opened = unit_v()
    val from = os_open(opened | src, O_RDONLY)
in
    if from >= 0 then let
        prval Some_v(reading) = opened
        val copied = copy_to_new(reading | from, dst, mode)
        val () = fd_close(reading | from)
    in
        copied
    end else let
        prval None_v() = opened
    in
        EffectFailed(IngressIoFailed())
    end
end

fn is_regular(st: &FileStat):<> bool = g0uint_land(st.st_mode, S_IFMT) = S_IFREG

fn mode_for_copy(st: &FileStat):<> uint = copied_mode(st.st_mode)

implement copy_file(src, dst) = let
    val () = performance_note(PERF_FILE_WRITES, 1)
    var st: FileStat?
in
    if os_lstat(src, st) = 0 then let
        prval () = opt_unsome(st)
        val regular = is_regular(st)
        val mode = mode_for_copy(st)
        prval () = topize(st)
    in
        if regular then
            copy_regular(src, dst, mode)
        else
            EffectFailed(IngressIoFailed())
    end else let
        prval () = opt_unnone(st)
    in
        EffectFailed(IngressIoFailed())
    end
end
