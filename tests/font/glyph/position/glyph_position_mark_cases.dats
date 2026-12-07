#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_mark.sats"
staload "font/glyph/position/glyph_position_contracts.sats"
staload "font/opentype/tables/opentype_fixture.sats"
#include "font/opentype/position/gpos_test_mark_ligature.hats"
#include "font/opentype/position/gpos_test_mark_matrix.hats"

fun gpos_mark_ligature_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestMarkLigatureRead =
    test_mark_ligature_parse(b, span, glyphs)

fun gpos_mark_matrix_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): TestMarkMatrixRead(kind) = test_mark_matrix_parse(b, span, glyphs, domain)

fun glyph_position_mark_matrix_t_at{kind:int}{nb:nat}{m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkMatrixOf(kind, m),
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
        glyph_position_mark_matrix(b, table, inner_, positioned, flags, set, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_position_mark_matrix(b, table, h_, positioned, flags, set, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_position_mark_matrix_t_bound{kind:int}{nb:nat}(
    b: !BufN(nb),
    table: !TestMarkMatrix(kind),
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val+ TestMarkMatrix(m, inner) = table
in
    (* The table was bound to the first m bytes of its image: the one comparison of the query. *)
    if m <= bufn_capacity(b) then
        glyph_position_mark_matrix_t_at(b, inner, metadata, positioned, flags, set, selection)
    else
        GlyphPositionResult(positioned, PositionReference(), 0, 0)
end

fun glyph_position_mark_matrix_t{kind:int}(
    b: !Buf,
    table: !TestMarkMatrix(kind),
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val () = buf_index_borrow(b)
    val r =
        glyph_position_mark_matrix_t_bound(b, table, metadata, positioned, flags, set, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_position_mark_ligature_t_at{nb:nat}{m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkLigatureOf(m),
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
        glyph_position_mark_ligature(b, table, inner_, positioned, flags, set, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_position_mark_ligature(b, table, h_, positioned, flags, set, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_position_mark_ligature_t_bound{nb:nat}(
    b: !BufN(nb),
    table: !TestMarkLigature,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val+ TestMarkLigature(m, inner) = table
in
    (* The table was bound to the first m bytes of its image: the one comparison of the query. *)
    if m <= bufn_capacity(b) then
        glyph_position_mark_ligature_t_at(b, inner, metadata, positioned, flags, set, selection)
    else
        GlyphPositionResult(positioned, PositionReference(), 0, 0)
end

fun glyph_position_mark_ligature_t(
    b: !Buf,
    table: !TestMarkLigature,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult = let
    val () = buf_index_borrow(b)
    val r =
        glyph_position_mark_ligature_t_bound(b, table, metadata, positioned, flags, set, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun matrix_position_test_failed{kind:int}(): TestMarkMatrix(kind) = anth_die_box()

fun ligature_position_test_failed(): TestMarkLigature = anth_die_box()

fun words(): string = "0001 000C 0014 0002 001C 0032 0001 0002 0007 0008 0001 0002 0005 0006 0002 0000 000A 0001 0010 0001 000A 0014 0001 001E 0028 0002 000A 0010 0000 0016 0001 0064 00C8 0001 012C 0190 0001 01F4 0258"

fun ligature_table(b: !Buf): TestMarkLigature =
    case+ gpos_mark_ligature_parse_t(b, position_test_span(b), 128) of
    | ~TestMarkLigatureRejected(e) => ligature_position_test_failed()
    | ~TestMarkLigatureAccepted(t) => t

fun table{kind:int}(b: !Buf, d: GposMarkMatrixDomain(kind)): TestMarkMatrix(kind) =
    case+ gpos_mark_matrix_parse_t(b, position_test_span(b), 128, d) of
    | ~TestMarkMatrixRejected(e) => matrix_position_test_failed()
    | ~TestMarkMatrixAccepted(t) => t

fun base(d: GlyphPositionDirection, want: int): Nat = let
    val b = position_test_fixture(words(), TestBaseClasses())
    val t = table(b, MarkToBase())
    and m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0007 0008", errors)
    val p = position_test_take(
        glyph_position_mark_matrix_t(b, t, m, p, position_test_flags(), 0, position_test_all()),
        3,
        2,
        errors
    )
    val () =
        errors :=
            errors
                + position_test_values(p, 1, 0, 0, 90, 180)
                + position_test_values(p, 2, 0, 0, 270, 360)
    val p = position_test_frozen(glyph_position_finish(p, d), errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 1, 0, 0, want, 180)
                + position_test_values(p, 2, 0, 0, want + 180, 360)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_mark_matrix_dispose(t)
    and () = buf_free(b)
in
    errors
end

fun mark(): Nat = let
    val b = position_test_fixture(words(), TestMarkClasses())
    val () = ot_fixture_put16(b, 26, 7)
    val t = table(b, MarkToMark())
    and m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0007 0008", errors)
    val p = position_test_take(
        glyph_position_mark_matrix_t(b, t, m, p, position_test_flags(), 0, position_test_all()),
        3,
        2,
        errors
    )
    val () =
        errors :=
            errors
                + position_test_values(p, 1, 0, 0, 90, 180)
                + position_test_values(p, 2, 0, 0, 470, 740)
    val p = position_test_frozen(glyph_position_finish(p, PositionLTR()), errors)
    val () = errors := errors + position_test_values(p, 2, 0, 0, ~464, 740)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_mark_matrix_dispose(t)
    and () = buf_free(b)
in
    errors
end

fun ligature(): Nat = let
    val b = position_test_fixture(
        "0001 000C 0014 0002 001C 0032 0001 0002 0007 0008 0001 0002 0005 0006 0002 0000 000A 0001 0010 0001 000A 0014 0001 001E 0028 0002 0006 0022 0002 000A 0010 0000 0016 0001 0064 00C8 0001 012C 0190 0001 01F4 0258 0001 0006 0000 0001 02BC 0320",
        TestBaseClasses()
    )
    val t = ligature_table(b)
    val m = position_test_metadata(b)
    var errors: Nat = 0
    val p = position_test_run("0005 0008", errors)
    val p = position_test_take(
        glyph_position_mark_ligature_t(b, t, m, p, position_test_flags(), 0, position_test_all()),
        2,
        1,
        errors
    )
    val () = errors := errors + position_test_values(p, 1, 0, 0, 470, 560)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_mark_ligature_dispose(t)
    and () = buf_free(b)
in
    errors
end

implement position_test_mark_cases() =
    base(PositionLTR(), ~934) + base(PositionRTL(), 90) + mark() + ligature()
