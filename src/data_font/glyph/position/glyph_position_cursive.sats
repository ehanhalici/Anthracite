staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

(* Lookup RightToLeft chooses the cross-axis attachment root; paragraph
   direction separately chooses horizontal advance adjustments. *)
fun glyph_position_cursive{nb:nat}{m:nat | m <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    table: !GposCursiveOf(m),
    metadata: !GlyphMetadataOf(gm),
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    direction: GlyphPositionDirection
): GlyphPositionResult
