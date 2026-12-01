#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"

implement text_file_free(r) =
    case+ r of
    | ~TextFile(b) => buf_free(b)
    | ~TextFileError(code) => ()

(* The scans below walk p up to the end e = p + n of their range; the next position p + 1 is
   written as e - (n - 1), a difference of naturals, so it fits an int with no upper bound on e. *)
fun find_byte{n,p:nat} .<n>. (
    n: int(n),
    b: !Buf,
    p: int(p),
    e: int(p + n),
    ch: int
): [q:int | p <= q; q <= p + n] int(q) =
    if n = 0 then
        p
    else if ieq(buf_peek(b, p), ch) then
        p
    else
        find_byte(n - 1, b, e - (n - 1), e, ch)

implement text_line_span(b, p, endpos) = find_byte(endpos - p, b, p, endpos, 10)

implement text_find_span(b, p, endpos, value) = find_byte(endpos - p, b, p, endpos, value)

(* A negative start or end enters indexed code once, by the test below: p0 < 0 is rejected visibly, a start past the end is an empty range. *)
implement text_find_byte(b, p, endpos, value) = let
    val [e:int] len = airlock_int(endpos)
    val [s:int] p0 = airlock_int(p)
in
    if p0 >= 0 then (
        if p0 <= len then
            find_byte(len - p0, b, p0, len, value)
        else
            p
    ) else let
        val () = println!("event=text_source status=rejected reason=negative_position")
    in
        p
    end
end

implement text_line_end(b, p, endpos) = text_find_byte(b, p, endpos, 10)

fun skip_blank{n,p:nat} .<n>. (
    n: int(n),
    b: !Buf,
    p: int(p),
    e: int(p + n)
): [q:int | p <= q; q <= p + n] int(q) =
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

implement text_skip_space(b, p, endpos) = let
    val [e:int] len = airlock_int(endpos)
    val [s:int] p0 = airlock_int(p)
in
    if p0 >= 0 then (
        if p0 <= len then
            skip_blank(len - p0, b, p0, len)
        else
            p
    ) else let
        val () = println!("event=text_source status=rejected reason=negative_position")
    in
        p
    end
end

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
): [q:int | p <= q; q <= p + n] @([r:int | ~1 <= r] int(r), int(q)) =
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

implement text_hex(b, p, endpos) = let
    val [e:int] len = airlock_int(endpos)
    val [s:int] p0 = airlock_int(p)
in
    if p0 >= 0 then (
        if p0 <= len then let
            val r = hex_run(len - p0, b, p0, len, 0)
            val () = p := r.1
        in
            r.0
        end else
            0
    ) else let
        val () = println!("event=text_source status=rejected reason=negative_position")
    in
        0
    end
end

(* The token byte at walks up to the token's size s = at + n; the next one, at + 1, is
   s - (n - 1), a difference of naturals. The source position is the caller's plain int. *)
fun token_matches{n,a:nat} .<n>. (
    n: int(n),
    b: !Buf,
    p: int,
    token: string,
    at: int(a),
    size: int(a + n)
): bool =
    if n = 0 then
        true
    else if ine(buf_peek(b, p), c_str_byte(token, at)) then
        false
    else
        token_matches(n - 1, b, iadd(p, 1), token, size - (n - 1), size)

fun token_delimiter(c: int): bool =
    ieq(c, 32) orelse ieq(c, 9) orelse ieq(c, 13) orelse ieq(c, 35) orelse ieq(c, 59)

implement text_token_is(b, start, endpos, token) = let
    val size = c_strlen(token)
    val [n:int] n = airlock_int(size)
    val finish = iadd(start, size)
in
    if igt(finish, endpos) then
        false
    else if ilt(finish, endpos) andalso not(token_delimiter(buf_peek(b, finish))) then
        false
    else if n >= 0 then
        token_matches(n, b, start, token, 0, n)
    else let
        val () = println!("event=text_source status=rejected reason=negative_token_length")
    in
        false
    end
end
