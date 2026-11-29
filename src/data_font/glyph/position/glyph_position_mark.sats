staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

(* A single parsed subtable. Whole-lookup first-match priority is a separate
   scheduler responsibility. Missing GDEF classes are explicitly rejected. *)
fun glyph_position_mark_matrix{nb:nat}{kind:int}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    table: !GposMarkMatrix(kind),
    metadata: !GlyphMetadataOf(gm),
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult
fun glyph_position_mark_ligature{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    table: !GposMarkLigature,
    metadata: !GlyphMetadataOf(gm),
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPositionResult
