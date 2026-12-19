#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"

(* A failed read holds no buffer; its code is all that is left and nothing here uses it *)
implement text_file_free(r) =
    case+ r of
    | ~TextFile(b) => buf_free(b)
    | ~TextFileError(code) => seen_int(code) (* why: the code is not used; no buffer to free *)

(* The scans below walk p up to the end e = p + n of their range; the next position p + 1 is
   written as e - (n - 1), a difference of naturals, so it fits an int with no upper bound on e. *)
fun find_byte{n,p:nat} .<n>. (
    n: int(n),
    b: !Buf,
    p: int(p),
    e: int(p + n),
    ch: int
):<1> [q:int | p <= q; q <= p + n] int(q) =
    if n = 0 then
        p
    else if ieq(buf_peek(b, p), ch) then
        p
    else
        find_byte(n - 1, b, e - (n - 1), e, ch)

implement text_line_span(b, p, endpos) = find_byte(endpos - p, b, p, endpos, 10)

implement text_find_span(b, p, endpos, value) = find_byte(endpos - p, b, p, endpos, value)

fun skip_blank{n,p:nat} .<n>. (
    n: int(n),
    b: !Buf,
    p: int(p),
    e: int(p + n)
):<1> [q:int | p <= q; q <= p + n] int(q) =
    if n = 0 then
        p
    else let
        val c = buf_peek(b, p)
    in
        if ieq(c, 32) orelse ieq(c, 9) orelse ieq(c, 13) then
            skip_blank(n - 1, b, e - (n - 1), e)
        else
            p
    end

implement text_skip_span(b, p, endpos) = skip_blank(endpos - p, b, p, endpos)

(* A byte that is no hex digit gives ~1; every digit is within 0..15. *)
fn hex_digit{c:int}(c: int(c)):<> [d:int | ~1 <= d; d <= 15] int(d) =
    if c < 48 then
        ~1
    else if c <= 57 then
        c - 48
    else if c < 65 then
        ~1
    else if c <= 70 then
        c - 55
    else if c < 97 then
        ~1
    else if c <= 102 then
        c - 87
    else
        ~1

fun hex_run{n,p,v:nat} .<n>. (
    n: int(n),
    b: !Buf,
    p: int(p),
    e: int(p + n),
    value: int(v)
):<1> [q:int | p <= q; q <= p + n] @([r:int | ~1 <= r] int(r), int(q)) =
    if n = 0 then
        @(value, p)
    else let
        val digit = hex_digit(buf_peek(b, p))
    in
        if digit < 0 then
            @(value, p)
        else if value > 134217727 then
            @(~1, p)
        else
            hex_run(n - 1, b, e - (n - 1), e, value * 16 + digit)
    end

implement text_hex_span(b, p, endpos) = hex_run(endpos - p, b, p, endpos, 0)

fn token_delimiter(c: int):<1> bool =
    ieq(c, 32) orelse ieq(c, 9) orelse ieq(c, 13) orelse ieq(c, 35) orelse ieq(c, 59)

(* The token byte k = q - start is read only while the bytes before it were not NUL, so the scan
   never reads past the token's terminator; it stops at the terminator, at endpos or at a
   mismatch, and the static span endpos - q is the measure. *)
fun token_from{len,p,q:nat | p <= q; q <= len} .<len-q>. (
    b: !Buf,
    start: int(p),
    q: int(q),
    endpos: int(len),
    token: string
):<1> bool = let
    val t = c_str_byte(token, q - start)
in
    if ieq(t, 0) then
        q = endpos orelse token_delimiter(buf_peek(b, q))
    else if q >= endpos then
        false
    else if ine(buf_peek(b, q), t) then
        false
    else
        token_from(b, start, endpos - ((endpos - q) - 1), endpos, token)
end

implement text_token_is(b, start, endpos, token) = token_from(b, start, start, endpos, token)
