#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/utf8_encoding.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"
staload "search/literal/literal_search.sats"
staload "search/literal/literal_work.sats"

macdef UTF8_TWO_BYTE_SCALAR_LIMIT = 2048
macdef UTF8_THREE_BYTE_SCALAR_LIMIT = WORD16_MODULUS
macdef UTF8_TWO_CONTINUATION_DIVISOR = 4096
macdef UTF8_THREE_CONTINUATION_DIVISOR = 262144

#include "search/private/ix_words/ix_push32.hats"

fn append_byte(
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _,
    byte: int,
    start: int,
    finish: int
):<1> void = let
    val () = buf_push(text, byte)
    val () = ix_push32(starts, start)
in
    ix_push32(ends, finish)
end

(* The continuation bytes of a scalar: 0x80 plus six bits, from the low group up (the place
   values are 1, 64 and 4096). *)
fn continuation_low{c:nat}(cp: int(c)):<> [b:int | 128 <= b; b <= 191] int(b) =
    UTF8_CONTINUATION_BASE + cp % UTF8_CONTINUATION_RADIX

fn continuation_mid{c:nat}(cp: int(c)):<> [b:int | 128 <= b; b <= 191] int(b) =
    UTF8_CONTINUATION_BASE + (cp / UTF8_CONTINUATION_RADIX) % UTF8_CONTINUATION_RADIX

fn continuation_high{c:nat}(cp: int(c)):<> [b:int | 128 <= b; b <= 191] int(b) =
    UTF8_CONTINUATION_BASE + (cp / UTF8_TWO_CONTINUATION_DIVISOR) % UTF8_CONTINUATION_RADIX

(* The UTF-8 bytes of a scalar, each carrying the source span [start, finish). The lead byte is
   the class base plus the high part of the scalar; one to three continuation bytes follow. *)
fn append_scalar{c:nat | c <= I32_MAX}(
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _,
    cp: int(c),
    start: int,
    finish: int
):<1> void =
    if cp < ASCII_LIMIT then
        append_byte(text, starts, ends, cp, start, finish)
    else if cp < UTF8_TWO_BYTE_SCALAR_LIMIT then let
        val lead = UTF8_TWO_BYTE_BASE + cp / UTF8_CONTINUATION_RADIX
        val () = append_byte(text, starts, ends, lead, start, finish)
    in
        append_byte(text, starts, ends, continuation_low(cp), start, finish)
    end else if cp < UTF8_THREE_BYTE_SCALAR_LIMIT then let
        val lead = UTF8_THREE_BYTE_BASE + cp / UTF8_TWO_CONTINUATION_DIVISOR
        val () = append_byte(text, starts, ends, lead, start, finish)
        val () = append_byte(text, starts, ends, continuation_mid(cp), start, finish)
    in
        append_byte(text, starts, ends, continuation_low(cp), start, finish)
    end else let
        val lead = UTF8_FOUR_BYTE_BASE + cp / UTF8_THREE_CONTINUATION_DIVISOR
        val () = append_byte(text, starts, ends, lead, start, finish)
        val () = append_byte(text, starts, ends, continuation_high(cp), start, finish)
        val () = append_byte(text, starts, ends, continuation_mid(cp), start, finish)
    in
        append_byte(text, starts, ends, continuation_low(cp), start, finish)
    end

(* The decoder yields a scalar below 2^21 (Utf8Value), so the case table is asked for a
   natural number. *)
fun fold{t,e,l,p:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX; p <= l} .<l-p>. (
    table: !BufN(t),
    count: int(e),
    source: !Buf,
    p: int(p),
    length: int(l),
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _
):<1> void =
    if p >= length then
        ()
    else let
        val unit = utf8_unit_of{p}{l}(utf8_advance(source, length, p))
        val () = append_scalar(
            text,
            starts,
            ends,
            literal_case_lookup(table, count, unit.cp),
            p,
            unit.next
        )
    in
        fold(table, count, source, unit.next, length, text, starts, ends)
    end

implement literal_fold(table, count, source, text, starts, ends) =
    fold(table, count, source, 0, buf_len(source), text, starts, ends)
