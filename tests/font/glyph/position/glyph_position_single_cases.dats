#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_single.sats"
staload "font/glyph/position/glyph_position_contracts.sats"
#include "font/opentype/position/gpos_test_single.hats"

fun gpos_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestSingleRead =
    test_single_parse(b, span, glyphs)

fun glyph_position_single_t_at{nb:nat}{m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposSingleOf(m),
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_position_single(b, table, inner_, positioned, flags, set, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_position_single(b, table, h_, positioned, flags, set, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_position_single_t_bound{nb:nat}(
    b: !BufN(nb),
    table: !TestSingle,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val+ TestSingle(m, inner) = table
in
    (* The table was bound to the first m bytes of its image: the one comparison of the query. *)
    if m <= bufn_capacity(b) then
        glyph_position_single_t_at(b, inner, metadata, positioned, flags, set, selection)
    else
        GlyphPositionResult(positioned, PositionReference(), 0, 0)
end

fun glyph_position_single_t(
    b: !Buf,
    table: !TestSingle,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val () = buf_index_borrow(b)
    val r = glyph_position_single_t_bound(b, table, metadata, positioned, flags, set, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun single_position_test_failed(): TestSingle = anth_die_box()

fun table(b: !Buf): TestSingle =
    case+ gpos_single_parse_t(b, position_test_span(b), 128) of
    | ~TestSingleRejected(e) => single_position_test_failed()
    | ~TestSingleAccepted(t) => t

fun basic(): Nat = let
    val b = position_test_fixture("0001 000A 0005 FFFF 0002 0001 0002 0005 0006", TestBaseClasses())
    val t = table(b)
    and m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0006 0007", errors)
    val p = position_test_take(
        glyph_position_single_t(b, t, m, p, position_test_flags(), 0, position_test_all()),
        3,
        2,
        errors
    )
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1026, 0, ~1, 0)
                + position_test_values(p, 1, 2, 0, ~1, 0)
                + position_test_values(p, 2, 0, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_single_dispose(t)
    and () = buf_free(b)
in
    errors
end

fun atomic(): Nat = let
    val b = position_test_fixture("0001 000A 0005 FFFF 0002 0001 0002 0005 0006", TestBaseClasses())
    val t = table(b)
    and m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0006", errors)
    val () = position_test_set(
        p,
        1,
        @{
            xAdvance = SIGNED_INT_MAX_VALUE,
            yAdvance = 0,
            xOffset = 0,
            yOffset = 0,
            attachment = AttachmentNone(),
            parent = ~1,
            anchorX = 0,
            anchorY = 0
        }
    )
    val+ ~GlyphPositionResult(p, status, v, matches) =
        glyph_position_single_t(b, t, m, p, position_test_flags(), 0, position_test_all())
    val ok =
        case+ status of
        | PositionOverflow() => true
        | PositionReady() => false
        | PositionDomain() => false
        | PositionReference() => false
        | PositionCapacity() => false
        | PositionVariation() => false
    val () = errors := (errors + test_miss(ok andalso ieq(v, 0) andalso ieq(matches, 0)))
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1024, 0, 0, 0)
                + position_test_values(p, 1, SIGNED_INT_MAX_VALUE, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_single_dispose(t)
    and () = buf_free(b)
in
    errors
end

implement position_test_single_cases() = basic() + atomic()
