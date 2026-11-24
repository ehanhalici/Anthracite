staload "mem.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stage_types.sats"
(* Script stages own ordered plan IDs and one uniform glyph selection.
   Different feature masks belong to separate stages. One scratch run and
   reusable workspace cover every lookup; any late failure rolls all back. *)
fun glyph_substitution_stage_parse{n,m:nat}(b: !Buf,table: !OtLayoutTable(1,0),plan: !OtStagePlan(1,n,m),
  metadata: !GlyphMetadata,options: GlyphSubstitutionOptions): GlyphSubstitutionStageRead
fun glyph_substitution_stage_parse_in{n,m:nat}{nb:nat}(b: !BufN(nb),table: !OtLayoutTable(1,0),plan: !OtStagePlan(1,n,m),
  metadata: !GlyphMetadata,options: GlyphSubstitutionOptions): GlyphSubstitutionStageRead
fun glyph_substitution_stage_apply{nb:nat}(b: !BufN(nb),stage: !GlyphSubstitutionStage,metadata: !GlyphMetadata,
  run: GlyphRun(1)): GlyphSubstitutionStageResult
fun glyph_substitution_stage_budget{nb:nat}(b: !BufN(nb),stage: !GlyphSubstitutionStage,metadata: !GlyphMetadata,
  run: GlyphRun(1),remaining: &int >> int): GlyphSubstitutionStageResult
fun glyph_substitution_stage_dispose(stage: GlyphSubstitutionStage): void
