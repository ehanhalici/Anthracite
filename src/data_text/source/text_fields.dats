#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "data_text/source/text_fields.sats"

(* Each field skipped moves past its semicolon, so the position after it is at most finish. *)
fun field{n,len,p:nat | p <= len} .<n>. (
    n: int(n),
    source: !Buf,
    start: int(p),
    finish: int(len)
):<1> [q:int | p <= q; q <= len] int(q) =
    if n = 0 then
        start
    else let
        val separator = text_find_span(source, start, finish, 59)
    in
        if separator >= finish then
            finish
        else
            field(n - 1, source, finish - ((finish - separator) - 1), finish)
    end

implement text_field_span(source, start, finish, index) = field(index, source, start, finish)

(* ~1: overflow past the 31-bit range; any other result is a non-negative number. The digit at p
   lies in [p, e) with e = p + n; the next position is e - (n - 1). *)
fun decimal{n,p,v:nat} .<n>. (
    n: int(n),
    source: !Buf,
    p: int(p),
    e: int(p + n),
    value: int(v)
):<1> [q:int | p <= q; q <= p + n] @([r:int | ~1 <= r] int(r), int(q)) =
    if n = 0 then
        @(value, p)
    else let
        val byte = buf_peek(source, p)
    in
        if byte < 48 then
            @(value, p)
        else if byte > 57 then
            @(value, p)
        else if value > 214748364 then
            @(~1, p)
        else if not((value < 214748364) + (byte <= 55)) then
            @(~1, p) (* the digit would pass 2^31 - 1 *)
        else
            decimal(n - 1, source, e - (n - 1), e, value * 10 + (byte - 48))
    end

implement text_decimal_span(source, start, finish) = let
    val @(value, q) = decimal(finish - start, source, start, finish, 0)
in
    if q = start then @(~1, q) else @(value, q)
end
