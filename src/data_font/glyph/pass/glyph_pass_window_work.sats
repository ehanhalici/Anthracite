staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
typedef GlyphWindowRows = @{status=GlyphWindowStatus,count=int,input=int}
fun glyph_window_status_valid(status: GlyphWindowStatus): bool
fun glyph_window_span_valid(span: GlyphWindowSpan,limits: OtContextLimits,capacity: int): bool
fun glyph_window_reverse(glyphs: !Buf,nodes: !Buf,count: int): void
fun glyph_window_write{n:nat}(s: !GlyphStorage(n),node: GlyphNode(n),glyphs: !Buf,nodes: !Buf,index: int): void
fun glyph_window_back{n:nat}(b: !Buf,m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  o: GlyphWindowSelection,node: GlyphNode(n),maximum: int,glyphs: !Buf,nodes: !Buf,remaining: &int >> _): GlyphWindowRows
fun glyph_window_forward{n:nat}(b: !Buf,m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  o: GlyphWindowSelection,node: GlyphNode(n),maximum: int,inputMaximum: int,start: int,glyphs: !Buf,nodes: !Buf,remaining: &int >> _): GlyphWindowRows
fun glyph_window_check{n:nat}(b: !Buf,m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  o: GlyphWindowSelection,node: GlyphNode(n)): GlyphWindowStatus
