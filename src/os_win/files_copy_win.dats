(* The copy of a file (os/files.sats copy_file): of a file alone, a link is none, to a path where nothing is
   yet. It has the bytes and no attribute of the one copied from, so it may be written. A copy that is not
   whole on the disk is removed. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/files.sats"
staload "os_win/handle.sats"
staload "os_win/wide.sats"
staload "os_win/files_c.sats"
staload "os_win/files_io.sats"
staload "os_win/files_swap.sats"

#define COPY_BLOCK_BYTES 4096

typedef CopyBlock = @[byte][COPY_BLOCK_BYTES]

(* The blocks of one copy, 4 TiB of them: a file that grows as it is read has no end of its own. *)
#define COPY_BLOCKS_MAX 1073741824

(* The bytes of one file from where it stands to its end into the other, a block at a time. *)
fun copy_blocks{f,t:addr}{l:addr}{b:nat} .<b>. (
    reading: !Held(f), writing: !Held(t), at: !array_v(byte, l, COPY_BLOCK_BYTES) | from: ptr(f),
    to: ptr(t),
    block: ptr(l),
    left: Budget(b)
):<!ntm,!ref,!wrt> Effected =
    case+ budget_check(left) of
    | BudgetExhausted() => EffectFailed(IngressTooLarge())
    | BudgetLeft() => let
            val got = handle_read_array(reading, at | from, block, COPY_BLOCK_BYTES)
        in
            if got = 0 then
                EffectDone()
            else if got < 0 then
                EffectFailed(IngressIoFailed())
            else
                case+ handle_write_array(writing, at | to, block, got) of
                | ~EffectDone() =>
                    copy_blocks(reading, writing, at | from, to, block, budget_spend(left))
                | ~EffectFailed(e) => EffectFailed(e)
        end

(* A new file, this copy's alone while it is written. *)
fn copy_file_way():<> OpenAs =
    @{access = GENERIC_WRITE, share = 0u, how = CREATE_NEW, flags = FILE_ATTRIBUTE_NORMAL}

(* What is left of the open file from into a new file at dst. *)
fn copy_to_new{f:addr}(reading: !Held(f) | from: ptr(f), dst: !Wide):<1> Effected =
    case+ open_wide(dst, copy_file_way()) of
    | ~NotOpened(_) => EffectFailed(IngressIoFailed())
    | ~Opened(writing | to) => let
            var block: CopyBlock?
            val () = array_initize_elt<byte>(block, i2sz(COPY_BLOCK_BYTES), byte_of_int(0))
            val left = budget_make(COPY_BLOCKS_MAX)
            val written = copy_blocks(reading, writing, view@(block) | from, to, addr@(block), left)
        in
            case+ handle_finish(writing | to, written) of
            | ~EffectDone() => EffectDone()
            | ~EffectFailed(e) => let
                    val () = wide_removed(dst)
                in
                    EffectFailed(e)
                end
        end

(* The file itself is opened, so what is asked of it and what is read is of the same one. *)
fn source_way():<> OpenAs =
    @{
        access = GENERIC_READ,
        share = share_all(),
        how = OPEN_EXISTING,
        flags = g0uint_lor(FILE_FLAG_OPEN_REPARSE_POINT, FILE_FLAG_SEQUENTIAL_SCAN)
    }

fn copied_from(src: string, dst: !Wide):<1> Effected =
    case+ open_path(src, source_way()) of
    | ~NotOpened(_) => EffectFailed(IngressIoFailed())
    | ~Opened(reading | from) => let
            val found = found_of(reading | from)
            val regular = found.exists andalso not(found.directory) andalso not(found.link)
            val copied = (
                if regular then
                    copy_to_new(reading | from, dst)
                else
                    EffectFailed(IngressIoFailed())
            ): Effected
            val () = handle_close(reading | from)
        in
            copied
        end

implement copy_file(src, dst) = let
    val () = performance_note(PERF_FILE_WRITES, 1)
in
    case+ wide_path(dst) of
    | ~WideRefused() => EffectFailed(IngressIoFailed())
    | ~WideReady(to) => let
            val copied = copied_from(src, to)
            val () = wide_free(to)
        in
            copied
        end
end
