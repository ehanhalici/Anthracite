#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os/beside_names.sats"
staload "os_win/files_names.sats"

macdef CHAR_SPACE = 32
macdef CHAR_DOT = 46
macdef CHAR_UNDERLINE = 95

(* A byte a name on Windows may have; an '_' stands for any other, and for a space or a '.', which may not be
   the last. The hash tells two names apart that become one so. *)
fn name_byte(c: ByteValue):<> ByteValue =
    if c <= CHAR_SPACE then
        CHAR_UNDERLINE
    else
        case+ c of
        | 34 => CHAR_UNDERLINE
        | 42 => CHAR_UNDERLINE
        | 58 => CHAR_UNDERLINE
        | 60 => CHAR_UNDERLINE
        | 62 => CHAR_UNDERLINE
        | 63 => CHAR_UNDERLINE
        | 92 => CHAR_UNDERLINE
        | 124 => CHAR_UNDERLINE
        | _ => c

fun push_name{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    made: &Buf >> _,
    b: !BufN(n),
    i: int(i),
    t: int(t)
):<1> void =
    if i < t then let
        val c = bufn_get(b, i)
        val last = (if i + 1 = t then c = CHAR_DOT else false): bool
        val () = buf_push(made, if last then CHAR_UNDERLINE else name_byte(c))
    in
        push_name(made, b, i + 1, t)
    end

fn push_copy_name{n:nat | n <= SZ_MAX}(made: &Buf >> _, path: !BufN(n)):<1> void = let
    val size = bufn_len(path)
    val start = last_part(path)
    val () = push_hash(made, path, 0, size)
    val () = buf_push(made, CHAR_UNDERLINE)
    val stop = (
        if size - start > COPY_NAME_BYTES then
            character_start(path, start, start + COPY_NAME_BYTES)
        else
            size
    ): [r:nat | r <= n] int(r)
in
    if start <= stop then
        push_name(made, path, start, stop)
    else
        ()
end

fn text_of(s: string):<1> Buf = let
    var text: Buf = buf_make(cstr_len(s))
    val () = buf_push_cstr(text, s)
in
    text
end

implement copy_name(path) = let
    val path = text_of(path)
    var made: Buf = buf_make(COPY_NAME_BYTES + 32)
    val () = buf_index_borrow(path)
    val () = push_copy_name(made, path)
    val () = buf_unindex_borrow(path)
    val () = buf_free(path)
    val () = buf_terminate(made)
in
    made
end
