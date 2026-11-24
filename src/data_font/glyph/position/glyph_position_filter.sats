staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
fun glyph_position_filter_check(metadata: !GlyphMetadata,meta: GlyphRunMeta,glyphs: int,
  flags: OtLookupFlags,set: int): GlyphPositionStatus
fun glyph_position_eligible{nb:nat}(b: !BufN(nb),metadata: !GlyphMetadata,flags: OtLookupFlags,set: int,
  selection: GlyphSelection,core: GlyphCore): bool
