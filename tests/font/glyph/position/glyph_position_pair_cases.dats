#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_pair.sats"
staload "font/glyph/position/glyph_position_contracts.sats"
#include "font/opentype/position/gpos_test_pair.hats"

fun gpos_pair_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestPairRead =
    test_pair_parse(b, span, glyphs)

fun glyph_position_pair_t_at{nb:nat}{m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposPairsOf(m),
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
        glyph_position_pair(b, table, inner_, positioned, flags, set, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_position_pair(b, table, h_, positioned, flags, set, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_position_pair_t_bound{nb:nat}(
    b: !BufN(nb),
    table: !TestPair,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val+ TestPair(m, inner) = table
in
    (* The table was bound to the first m bytes of its image: the one comparison of the query. *)
    if m <= bufn_capacity(b) then
        glyph_position_pair_t_at(b, inner, metadata, positioned, flags, set, selection)
    else
        GlyphPositionResult(positioned, PositionReference(), 0, 0)
end

fun glyph_position_pair_t(
    b: !Buf,
    table: !TestPair,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val () = buf_index_borrow(b)
    val r = glyph_position_pair_t_bound(b, table, metadata, positioned, flags, set, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun pair_position_test_failed(): TestPair = anth_die_box()

fun table(b: !Buf): TestPair =
    case+ gpos_pair_parse_t(b, position_test_span(b), 128) of
    | ~TestPairRejected(e) => pair_position_test_failed()
    | ~TestPairAccepted(t) => t

fun ignore_marks(): OtLookupFlags =
    @{
        rtl = false,
        ignoreBase = false,
        ignoreLigature = false,
        ignoreMarks = true,
        useMarkSet = false,
        attachment = 0
    }

fun basic(): Nat = let
    val b = position_test_fixture(
        "0001 000C 0004 0000 0001 0012 0001 0001 0005 0001 0006 FFF6",
        TestBaseClasses()
    )
    val t = table(b)
    and m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0007 0006", errors)
    val p = position_test_take(
        glyph_position_pair_t(b, t, m, p, ignore_marks(), 0, position_test_all()),
        3,
        1,
        errors
    )
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1014, 0, 0, 0)
                + position_test_values(p, 1, 0, 0, 0, 0)
                + position_test_values(p, 2, 0, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_pair_dispose(t)
    and () = buf_free(b)
in
    errors
end

fun blocked(): Nat = let
    val b = position_test_fixture(
        "0001 000C 0004 0000 0001 0012 0001 0001 0005 0001 0006 FFF6",
        TestBaseClasses()
    )
    val t = table(b)
    and m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0006 0006", errors)
    val () = position_test_mask(p, 1, 2u)
    val p = position_test_take(
        glyph_position_pair_t(
            b,
            t,
            m,
            p,
            position_test_flags(),
            0,
            @{kind = GlyphMasked(), mask = 1u}
        ),
        3,
        0,
        errors
    )
    val () = errors := errors + position_test_values(p, 0, 1024, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_pair_dispose(t)
    and () = buf_free(b)
in
    errors
end

implement position_test_pair_cases() = basic() + blocked()
