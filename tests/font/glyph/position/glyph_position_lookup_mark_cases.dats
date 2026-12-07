#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_lookup.sats"
staload "font/glyph/position/glyph_position_contracts.sats"

fun ot_position_lookup_parse_t(b: !Buf, span: OtSpan, glyphs: int): OtPositionLookupRead = let
    val () = buf_index_borrow(b)
    val r = ot_position_lookup_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_position_lookup_t_bound{nb:nat}(
    b: !BufN(nb),
    lookup: !OtPositionLookup,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    selection: GlyphSelection,
    direction: GlyphPositionDirection
): GlyphPositionResult = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_position_lookup(b, lookup, inner_, positioned, selection, direction)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_position_lookup(b, lookup, h_, positioned, selection, direction)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_position_lookup_t(
    b: !Buf,
    lookup: !OtPositionLookup,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    selection: GlyphSelection,
    direction: GlyphPositionDirection
): GlyphPositionResult = let
    val () = buf_index_borrow(b)
    val r = glyph_position_lookup_t_bound(b, lookup, metadata, positioned, selection, direction)
    val () = buf_unindex_borrow(b)
in
    r
end

fun cached_mark_position_test_failed(): OtPositionLookup = anth_die_box()

fun table(b: !Buf): OtPositionLookup =
    case+ ot_position_lookup_parse_t(b, position_test_span(b), 128) of
    | ~PositionLookupRejected(e) => cached_mark_position_test_failed()
    | ~PositionLookupAccepted(t) => t

fun priority(): Nat = let
    val b = position_test_fixture(
        "0004 0000 0002 000A 0032 0001 000C 0012 0001 0018 0024 0001 0001 0007 0001 0001 0005 0001 0000 0006 0001 000A 0014 0001 0000 0001 000C 0012 0001 0018 0024 0001 0001 0007 0001 0001 0005 0001 0000 0006 0001 000A 0014 0001 0004 0001 0064 00C8",
        TestBaseClasses()
    )
    val t = table(b)
    and m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0007", errors)
    val p = position_test_take(
        glyph_position_lookup_t(b, t, m, p, position_test_all(), PositionLTR()),
        2,
        1,
        errors
    )
    val () = errors := errors + position_test_values(p, 1, 0, 0, 90, 180)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_lookup_dispose(t)
    and () = buf_free(b)
in
    errors
end

fun cursive(): Nat = let
    val b = position_test_fixture(
        "0003 0001 0001 0008 0001 000E 0002 0000 0016 001C 0000 0001 0002 0005 0006 0001 0064 00C8 0002 012C 0190 0007",
        TestBaseClasses()
    )
    val t = table(b)
    and m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0006", errors)
    val p = position_test_take(
        glyph_position_lookup_t(b, t, m, p, position_test_all(), PositionRTL()),
        2,
        1,
        errors
    )
    val p = position_test_frozen(glyph_position_finish(p, PositionRTL()), errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 924, 0, ~100, 200)
                + position_test_values(p, 1, 300, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_lookup_dispose(t)
    and () = buf_free(b)
in
    errors
end

implement position_test_lookup_mark_cases() = priority() + cursive()
