#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/utf8_encoding.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "win_win32/clip_text.sats"

(* ---- To Windows ---- *)

(* The place of the next line feed from i on, l when there is none. *)
fun line_end{m,l,i:nat | i <= l; l <= m; m <= SZ_MAX} .<l-i>. (
    text: !BufN(m),
    l: int(l),
    i: int(i)
):<> [k:nat | i <= k; k <= l] int(k) =
    if i >= l then
        l
    else if bufn_get(text, i) = CHAR_LF then
        i
    else
        line_end(text, l, i + 1)

fn follows_return{m,k:nat | k < m; m <= SZ_MAX}(text: !BufN(m), k: int(k)):<> bool =
    if k > 0 then
        bufn_get(text, k - 1) = CHAR_CR
    else
        false

fun lines_ended{m,l,i:nat | i <= l; l <= m; m <= SZ_MAX} .<l-i>. (
    text: !BufN(m),
    l: int(l),
    i: int(i),
    out: &Buf >> _
):<1> void = let
    val k = line_end(text, l, i)
    val () = buf_append_range(out, text, i, k - i)
in
    if k < l then let
        val () =
            if follows_return(text, k) then
                ()
            else
                buf_push(out, CHAR_CR)
        val () = buf_push(out, CHAR_LF)
    in
        lines_ended(text, l, k + 1, out)
    end else
        ()
end

implement text_for_windows(text) = let
    var out: Buf = buf_make(buf_len(text))
    val () = buf_index_borrow(text)
    val () = lines_ended(text, bufn_len(text), 0, out)
    val () = buf_unindex_borrow(text)
in
    out
end

(* ---- From Windows ---- *)

fn is_continuation(byte: ByteValue):<> bool =
    byte >= UTF8_CONTINUATION_BASE andalso byte <= UTF8_CONTINUATION_LIMIT

(* The byte at i is a carriage return, and a line feed comes behind it. *)
fn ends_line{m,l,i:nat | i < l; l <= m; m <= SZ_MAX}(text: !BufN(m), l: int(l), i: int(i)):<> bool =
    if bufn_get(text, i) <> CHAR_CR then
        false
    else if i + 1 < l then
        bufn_get(text, i + 1) = CHAR_LF
    else
        false

(* The bytes from i on go to dst from w on; the character that is being written begins at s. *)
fun lines_joined
    {m,l,i:nat | i <= l; l <= m; m <= SZ_MAX}
    {c,w,s:nat | s <= w; w <= c; c <= SZ_MAX}
    .<l-i>.
(
    text: !BufN(m),
    l: int(l),
    i: int(i),
    dst: !BufN(c),
    cap: int(c),
    w: int(w),
    s: int(s)
):<!wrt> [n:nat | n <= c] @(TextTaken(n), int(n)) =
    if i >= l then
        @(TextWhole(), w)
    else if ends_line(text, l, i) then
        lines_joined(text, l, i + 1, dst, cap, w, s)
    else let
        val byte = bufn_get(text, i)
        val s = (if is_continuation(byte) then s else w): [s:nat | s <= w] int(s)
    in
        if w < cap then let
            val () = bufn_set(dst, w, byte)
        in
            lines_joined(text, l, i + 1, dst, cap, w + 1, s)
        end else
            @(TextCut(), s)
    end

implement text_from_windows(text, dst, cap) = let
    val () = buf_index_borrow(text)
    val taken = lines_joined(text, bufn_len(text), 0, dst, cap, 0, 0)
    val () = buf_unindex_borrow(text)
in
    taken
end

(* ---- Units ---- *)

fun units_from{m,b,u:nat | b <= m; m <= SZ_MAX; 2 * u <= b} .<b-u>. (
    units: !BufN(m),
    bytes: int(b),
    u: int(u)
):<> [v:nat | 2 * v <= b] int(v) =
    if 2 * u + 1 < bytes then
        if bufn_get(units, 2 * u) = 0 andalso bufn_get(units, 2 * u + 1) = 0 then
            u
        else
            units_from(units, bytes, u + 1)
    else
        u

implement units_before_zero(units, bytes) = units_from(units, bytes, 0)
