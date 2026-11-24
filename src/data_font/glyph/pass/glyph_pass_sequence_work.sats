staload "mem.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
fun glyph_pass_sequence_check{kind:int}(lookup: !OtSequenceLookup(kind),metadata: !GlyphMetadata,
  meta: GlyphRunMeta): GlyphPassStatus
fun glyph_pass_sequence_eligible{nb:nat}(b: !BufN(nb),m: !GlyphMetadata,h: OtLookupInfo(1),
  selection: GlyphSelection,core: GlyphCore): bool
fun glyph_pass_alternate_walk{nb:nat}{n:nat}(b: !BufN(nb),t: !OtSequenceLookup(3),m: !GlyphMetadata,
  s: !GlyphStorage(n),meta: GlyphRunMeta,selection: GlyphSelection,choice: int): GlyphPassWalk
