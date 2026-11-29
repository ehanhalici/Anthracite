#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/source/text_fields.sats"

fun field{n:nat} .<n>. (n: int(n), source: !Buf, start: int, finish: int): int =
    if n = 0 then
        start
    else let
        val separator = text_find_byte(source, start, finish, 59)
    in
        if ige(separator, finish) then
            finish
        else
            field(n - 1, source, iadd(separator, 1), finish)
    end

(* A negative field index is rejected visibly and reads as a missing field (the end). *)
implement text_field(source, start, finish, index) = let
    val [i:int] n = airlock_int(index)
in
    if n >= 0 then
        field(n, source, start, finish)
    else let
        val () = println!("event=text_fields status=rejected reason=negative_index")
    in
        finish
    end
end

(* ~1: overflow past the 31-bit range; any other result is a non-negative number. *)
fun decimal{n,v:nat} .<n>. (
    n: int(n),
    source: !Buf,
    p: &int >> _,
    value: int(v)
): [r:int | ~1 <= r] int(r) =
    if n = 0 then
        value
    else let
        val [b:int] byte = airlock_int(buf_peek(source, p))
    in
        if byte < 48 then
            value
        else if byte > 57 then
            value
        else if value > 214748364 then
            ~1
        else if value = 214748364 andalso byte > 55 then
            ~1
        else let
            val () = p := iadd(p, 1)
        in
            decimal(n - 1, source, p, value * 10 + (byte - 48))
        end
    end

(* A finish before the position is an empty range: no digits, so ~1. *)
implement text_decimal(source, position, finish) = let
    val start = position
    val [n:int] len = airlock_int(isub(finish, position))
in
    if len < 0 then
        ~1
    else let
        val value = decimal(len, source, position, 0)
    in
        if ieq(position, start) then ~1 else value
    end
end

fun token_end{n:nat} .<n>. (n: int(n), source: !Buf, p: int): int =
    if n = 0 then
        p
    else let
        val byte = buf_peek(source, p)
    in
        if ieq(byte, 32) orelse ieq(byte, 9) orelse ieq(byte, 13) then
            p
        else
            token_end(n - 1, source, iadd(p, 1))
    end

(* A finish before the start is an empty range: the token ends at the start. *)
implement text_token_end(source, start, finish) = let
    val [n:int] len = airlock_int(isub(finish, start))
in
    if len >= 0 then
        token_end(len, source, start)
    else
        start
end
