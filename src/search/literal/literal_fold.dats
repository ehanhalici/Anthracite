#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"
#include "foundation/nat_ix.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"
staload "search/literal/literal_search.sats"
staload "search/literal/literal_work.sats"

macdef UTF8_TWO_BYTE_SCALAR_LIMIT = 2048
macdef UTF8_THREE_BYTE_SCALAR_LIMIT = WORD16_MODULUS
macdef UTF8_TWO_CONTINUATION_DIVISOR = UTF8_CONTINUATION_RADIX * UTF8_CONTINUATION_RADIX
macdef UTF8_THREE_CONTINUATION_DIVISOR = UTF8_TWO_CONTINUATION_DIVISOR * UTF8_CONTINUATION_RADIX

#include "search/private/ix_words/ix_push32.hats"

fun append_byte(
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _,
    byte: int,
    start: int,
    finish: int
): void = let
    val () = buf_push(text, byte)
    val () = ix_push32(starts, start)
in
    ix_push32(ends, finish)
end

fun encoded_size(cp: int): [n:int | 1 <= n; n <= 4] int(n) =
    if ilt(cp, ASCII_LIMIT) then
        1
    else if ilt(cp, UTF8_TWO_BYTE_SCALAR_LIMIT) then
        2
    else if ilt(cp, UTF8_THREE_BYTE_SCALAR_LIMIT) then
        3
    else
        4

fun continuation{n:nat} .<n>. (
    left: int(n),
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _,
    cp: int,
    divisor: int,
    start: int,
    finish: int
): void =
    if left = 0 then
        ()
    else let
        val byte = iadd(UTF8_CONTINUATION_BASE, imod(idiv(cp, divisor), UTF8_CONTINUATION_RADIX))
        val () = append_byte(text, starts, ends, byte, start, finish)
    in
        continuation(
            left - 1,
            text,
            starts,
            ends,
            cp,
            idiv(divisor, UTF8_CONTINUATION_RADIX),
            start,
            finish
        )
    end

fun append_scalar(
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _,
    cp: int,
    start: int,
    finish: int
): void = let
    val size = encoded_size(cp)
    val divisor =
        if ieq(size, 1) then
            1
        else if ieq(size, 2) then
            UTF8_CONTINUATION_RADIX
        else if ieq(size, 3) then
            UTF8_TWO_CONTINUATION_DIVISOR
        else
            UTF8_THREE_CONTINUATION_DIVISOR
    val base =
        if ieq(size, 1) then
            0
        else if ieq(size, 2) then
            UTF8_TWO_BYTE_BASE
        else if ieq(size, 3) then
            UTF8_THREE_BYTE_BASE
        else
            UTF8_FOUR_BYTE_BASE
    val () = append_byte(text, starts, ends, iadd(base, idiv(cp, divisor)), start, finish)
in
    continuation(
        size - 1,
        text,
        starts,
        ends,
        cp,
        idiv(divisor, UTF8_CONTINUATION_RADIX),
        start,
        finish
    )
end

(* The decoder yields a non-negative scalar (U+FFFD for bad bytes); a negative
   one cannot come from it and is logged, then read as U+FFFD. *)
fun scalar_nat(cp: int): [c:nat] int(c) = let
    val v = airlock_int(cp)
in
    if v >= 0 then
        v
    else let
        val () = println!("event=literal_fold status=rejected reason=negative_scalar value=", v)
    in
        UNICODE_REPLACEMENT_SCALAR
    end
end

fun fold{t,e,l,p:nat | 4 * (3 + 2 * e) <= t; p <= l} .<l-p>. (
    table: !BufN(t),
    count: int(e),
    source: !Buf,
    p: int(p),
    length: int(l),
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _
): void =
    if p >= length then
        ()
    else let
        val unit = utf8_unit_of{p}{l}(utf8_advance(source, length, p))
        val () = append_scalar(
            text,
            starts,
            ends,
            literal_case_lookup(table, count, scalar_nat(unit.cp)),
            p,
            unit.next
        )
    in
        fold(table, count, source, unit.next, length, text, starts, ends)
    end

implement literal_fold(table, count, source, text, starts, ends) =
    case+ nat_ix(buf_len(source)) of
    | ~Some_vt(length) => fold(table, count, source, 0, length, text, starts, ends)
    | ~None_vt() => println!("event=literal_fold status=rejected reason=negative_length")
