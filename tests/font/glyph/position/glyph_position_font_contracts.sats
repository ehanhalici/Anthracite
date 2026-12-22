staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/unicode/unicode_property.sats"

(* The graph of a positioning table with the rows of one plan, in plan order, over all glyphs. *)
datavtype PositionTestStage =
    {n:nat} PositionTestStage of (OtPositionGraph, OtShapeSchedule(2, n))

fun position_test_stage_dispose(stage: PositionTestStage): void
fun position_font_stage(b: !Buf, info: SfntInfo, m: !GlyphMetadata): PositionTestStage
fun position_test_stage_build(b: !Buf, span: OtSpan, m: !GlyphMetadata): PositionTestStage
fun position_font_initialized(
    face: !SfntFace,
    run: GlyphRun(2),
    ppem: natLte(65535)
): GlyphPositioned(0)
fun position_font_apply(
    face: !SfntFace,
    db: !UnicodeDb,
    joining: !PropertyMap(3),
    ppem: natLte(65535),
    oracle: string
): [ne:nat] int(ne)
fun position_font_scheduled(
    b: !Buf,
    info: SfntInfo,
    m: !GlyphMetadata,
    p: GlyphPositioned(0),
    errors: &Nat >> _
): GlyphPositioned(0)
