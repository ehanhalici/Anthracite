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
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_cursive_contracts.sats"
#include "font/opentype/position/gpos_test_cursive.hats"

fun gpos_cursive_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestCursiveRead =
    test_cursive_parse(b, span, glyphs)

implement gpos_cursive_fixture() =
    ot_fixture_words(
        "0001 000E 0002 0000 0016 001C 0000 0001 0002 0005 0006 0001 0064 00C8 0002 012C 0190 0007"
    )

fun sample(b: !Buf, t: !TestCursive): Nat = let
    val a = test_cursive_query(b, t, 5)
    and c = test_cursive_query(b, t, 6)
    val missing = test_cursive_query(b, t, 7)
    val pair = test_cursive_pair(b, t, 5, 6)
    and reverse = test_cursive_pair(b, t, 6, 5)
    val entry =
        case+ a.entry.kind of
        | AnchorMissing() => true
        | AnchorPresent() => false
    val exit =
        case+ c.exit.kind of
        | AnchorMissing() => true
        | AnchorPresent() => false
    val contour =
        case+ pair.entry.anchor.kind of
        | AnchorCoordinates() => false
        | AnchorContour() => ieq(pair.entry.anchor.point, 7)
        | AnchorDevices() => false
in
    if a.matched
        andalso c.matched
        andalso not(missing.matched)
        andalso pair.matched
        andalso not(reverse.matched)
        andalso entry
        andalso exit
        andalso contour
        andalso ieq(pair.exit.anchor.x, 100)
        andalso ieq(pair.entry.anchor.y, 400)
    then
        0
    else
        1
end

implement gpos_cursive_test_matches() = let
    val b = gpos_cursive_fixture()
    val errors = (
        case+ gpos_cursive_parse_t(b, ot_fixture_span(b), 10) of
        | ~TestCursiveRejected(e) => 1
        | ~TestCursiveAccepted(t) => let
                val errors: Nat = sample(b, t)
                val () = test_cursive_dispose(t)
            in
                errors
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end
