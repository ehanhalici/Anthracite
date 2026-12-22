#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "font/glyph/position/glyph_position_contracts.sats"
staload "font/opentype/tables/opentype_fixture.sats"
#include "font/opentype/tables/opentype_doors.hats"

fun ot_position_lookup_counted{n:nat}(
    b: !BufN(n),
    span: OtSpan,
    glyphs: int
): OtPositionLookupRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then
        ot_position_lookup_parse(b, span, g)
    else
        PositionLookupRejected(ot_error(OtGlyphDomain(), span))
end

fun ot_position_lookup_parse_t(b: !Buf, span: OtSpan, glyphs: int): OtPositionLookupRead = let
    val () = buf_index_borrow(b)
    val r = ot_position_lookup_counted(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun rejected(words: string): Nat = let
    val b = position_test_fixture(words, TestBaseClasses())
    val errors = (
        case+ ot_position_lookup_parse_t(b, position_test_span(b), 128) of
        | ~PositionLookupRejected(e) => 0
        | ~PositionLookupAccepted(t) => let
                val () = ot_position_lookup_dispose(t)
            in
                1
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

implement position_test_lookup_error_cases() =
    rejected(
        "0001 0000 0002 000A 0018 0003 0008 0004 0000 0001 0001 0005 0001 0008 0004 0005 0001 0002 0005 0006"
    )
        + rejected(
            "0009 0000 0002 000A 0012 0001 0001 0000 0010 0001 0002 0000 0016 0001 0008 0004 0000 0001 0001 0005 0001 0008 0004 0005 0001 0002 0005 0006"
        )
        + rejected("0001 0020 0000")
        + rejected("0007 0000 0001 0008 FFFF")
        + rejected("0007 0000 0000")
        + rejected("0008 0000 0000")
