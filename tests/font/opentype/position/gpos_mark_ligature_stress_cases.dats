#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_mark_ligature_contracts.sats"
#include "font/opentype/position/gpos_test_mark_ligature.hats"

fun gpos_mark_ligature_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestMarkLigatureRead =
    test_mark_ligature_parse(b, span, glyphs)

fun fixture(): Buf = let
    var b = ot_fixture_words(
        "0001 000C 0012 0001 0018 0024 0001 0001 0007 0001 0001 0005 0001 0000 0006 0001 0001 0002 0001 0004 FFFF"
    )
    val () = buf_extend(b, 131120)
in
    b
end

implement mark_ligature_test_stress() = let
    val b = fixture()
    val errors =
        case+ gpos_mark_ligature_parse_t(b, ot_fixture_span(b), 10) of
        | ~TestMarkLigatureRejected(e) => 1
        | ~TestMarkLigatureAccepted(t) => let
                val r = test_mark_ligature_query(b, t, 7, 5, 65534)
                val bad = test_mark_ligature_query(b, t, 7, 5, WORD16_MAX_VALUE)
                val () = test_mark_ligature_dispose(t)
            in
                if not(r.matched)
                    andalso not(bad.matched)
                    andalso ieq(r.components, WORD16_MAX_VALUE)
                    andalso ieq(r.mark.anchor.x, 1)
                    andalso ieq(r.mark.anchor.y, 2)
                then
                    0
                else
                    1
            end
    val () = buf_free(b)
in
    errors
end
