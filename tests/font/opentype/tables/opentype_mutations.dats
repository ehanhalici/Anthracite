#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_glyphs.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/tables/opentype_contracts.sats"
#include "font/opentype/tables/opentype_doors.hats"

datatype Check =
      CheckCoverage
    | CheckClass
    | CheckDevice

fun rejected(b: !Buf, s: OtSpan, test: Check, glyphs: int): Nat =
    case+ test of
    | CheckCoverage() => ot_fixture_reject_coverage(b, s, glyphs)
    | CheckClass() => ot_fixture_reject_class(b, s, glyphs)
    | CheckDevice() => ot_fixture_reject_device(b, s)

fun truncated{n:nat} .<n>. (n: int(n), b: !Buf, test: Check, size: int, errors: Nat): Nat =
    if n = 0 then
        errors
    else let
        val sized = buf_set_len_checked(b, airlock_int(8 + size))
        val next = (
            if sized then
                rejected(b, ot_fixture_span(b), test, WORD16_MAX_VALUE)
            else
                1
        ): Nat
    in
        truncated(n - 1, b, test, (size + 1), errors + next)
    end

fun prefixes(s: string, test: Check): Nat = let
    val b = ot_fixture_words(s)
    val size = (buf_len(b) - 8)
    val n = airlock_int(size)
    val errors = (if n >= 0 then truncated(n, b, test, 0, 0) else 1): Nat
    val () = buf_free(b)
in
    errors
end

fun invalid(s: string, test: Check, glyphs: int): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat = rejected(b, ot_fixture_span(b), test, glyphs)
    val () = buf_free(b)
    val () =
        if igt(errors, 0) then
            println!("event=opentype_invalid_accepted data=", s)
        else
            ()
in
    errors
end

fun spans(test: Check): Nat = let
    val b = ot_fixture_words("0001 0001 0001 0000")
    val c = rejected(b, @{offset = SIGNED_INT_MAX_VALUE, length = 1}, test, WORD16_MAX_VALUE)
    val d = rejected(b, @{offset = 8, length = SIGNED_INT_MAX_VALUE}, test, WORD16_MAX_VALUE)
    val () = buf_free(b)
in
    c + d
end

fun coverage_errors(): Nat =
    invalid("0003 0000", CheckCoverage(), WORD16_MAX_VALUE)
        + invalid("0001 0002 0003 0002", CheckCoverage(), WORD16_MAX_VALUE)
        + invalid("0001 0002 0003 0003", CheckCoverage(), WORD16_MAX_VALUE)
        + invalid("0001 0001 FFFF", CheckCoverage(), WORD16_MAX_VALUE)
        + invalid("0002 0001 0003 0002 0000", CheckCoverage(), WORD16_MAX_VALUE)
        + invalid("0002 0002 0000 0002 0000 0002 0003 0003", CheckCoverage(), WORD16_MAX_VALUE)
        + invalid("0002 0002 0000 0002 0000 0003 0003 0002", CheckCoverage(), WORD16_MAX_VALUE)
        + invalid("0001 0000", CheckCoverage(), 0)
        + invalid("0001 0000", CheckCoverage(), WORD16_MODULUS)

fun class_errors(): Nat =
    invalid("0000 0000", CheckClass(), WORD16_MAX_VALUE)
        + invalid("0001 FFFF 0002 0000 0001", CheckClass(), WORD16_MAX_VALUE)
        + invalid("0002 0001 0003 0002 0000", CheckClass(), WORD16_MAX_VALUE)
        + invalid("0002 0002 0000 0002 0000 0002 0003 0003", CheckClass(), WORD16_MAX_VALUE)
        + invalid("0002 0001 FFFF FFFF 0000", CheckClass(), WORD16_MAX_VALUE)
        + invalid("0001 0000 0000", CheckClass(), 0)
        + invalid("0002 0000", CheckClass(), WORD16_MODULUS)

fun device_errors(): Nat =
    invalid("000A 0009 0001 0000", CheckDevice(), WORD16_MAX_VALUE)
        + invalid("000A 000B 0000 0000", CheckDevice(), WORD16_MAX_VALUE)
        + invalid("000A 000B 8001 0000", CheckDevice(), WORD16_MAX_VALUE)
        + invalid("000A 000A 0001 0001", CheckDevice(), WORD16_MAX_VALUE)
        + invalid("000A 000A 0002 0001", CheckDevice(), WORD16_MAX_VALUE)
        + invalid("000A 000A 0003 0001", CheckDevice(), WORD16_MAX_VALUE)

fn array_valid_in{n:nat}(
    b: !BufN(n),
    span: OtSpan,
    header: int,
    count: int,
    glyphs: OtGlyphCount
): bool = let
    val s = ot_span_lift(span)
    val m = bufn_len(b)
in
    if ot_span_in(m, s) then
        ot_glyph_array_valid_in(b, s, airlock_int(header), airlock_int(count), glyphs)
    else
        false
end

fn ot_glyph_array_valid(
    b: !Buf,
    span: OtSpan,
    header: int,
    count: int,
    glyphs: OtGlyphCount
): bool = let
    val () = buf_index_borrow(b)
    val r = array_valid_in(b, span, header, count, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

(* A negative count is rejected as an invalid array (logged), a bounded array is accepted. *)
fun glyph_array_errors(): Nat = let
    val b = ot_fixture_words("0001 0002 0003")
    val s = ot_fixture_span(b)
    val negative = test_miss(not(ot_glyph_array_valid(b, s, 0, ~1, 10)))
    val inside = test_miss(ot_glyph_array_valid(b, s, 0, 3, 10))
    val outside = test_miss(not(ot_glyph_array_valid(b, s, 0, 3, 3)))
    val () = buf_free(b)
in
    (negative + (inside + outside))
end

implement ot_test_mutations() = let
    val a = prefixes("0001 0004 0000 0003 000A FFFE", CheckCoverage())
    val b = prefixes("0002 0002 0000 0001 0000 FFFD FFFE 0002", CheckCoverage())
    val c = prefixes("0001 0002 0003 0001 0000 FFFF", CheckClass())
    val d = prefixes("0002 0002 0000 0001 0001 FFFD FFFE FFFF", CheckClass())
    val e = prefixes("000A 0012 0001 0000 0000", CheckDevice())
    val f = spans(CheckCoverage()) + spans(CheckClass()) + spans(CheckDevice())
    val rows = test_miss(not(ot_rows_fit(@{offset = 0, length = 8}, 4, SIGNED_INT_MAX_VALUE, 6)))
in
    (a + b + c + d + e + f + rows)
        + glyph_array_errors()
        + coverage_errors()
        + class_errors()
        + device_errors()
end
