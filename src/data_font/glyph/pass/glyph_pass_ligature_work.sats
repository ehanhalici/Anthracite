staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
datatype GlyphLigatureKind = LigatureCompound | LigatureBaseMarks | LigatureMarks
datatype GlyphLigatureAffinity = LigatureCompatible | LigatureIncompatible | LigatureAffinityCapacity
typedef GlyphLigatureInput = @{count=int,status=GlyphPassStatus}
typedef GlyphLigatureMerge = @{status=GlyphPassStatus,meta=GlyphRunMeta}
typedef GlyphLigatureStep = @{next=int,matched=bool,status=GlyphPassStatus}
(* nodes and weights are BufN tables of c / d bytes; the node count is parsed once per match
   (1 <= k, 4*k <= c, 4*k <= d) and every walk over them is then proven. *)
fun glyph_ligature_input{n,c:nat}(b: !Buf,m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  flags: OtLookupFlags,set: int,selection: GlyphSelection,node: int,maximum: int,
  glyphs: !Buf,nodes: !BufN(c),remaining: &int >> _): GlyphLigatureInput
fun glyph_ligature_kind{n,c:nat}{k:pos | 4*k <= c}(m: !GlyphMetadata,s: !GlyphStorage(n),nodes: !BufN(c),count: int(k)): GlyphLigatureKind
fun glyph_ligature_affinity{n:nat}(b: !Buf,m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  flags: OtLookupFlags,set: int,first: int,candidate: int,remaining: &int >> _): GlyphLigatureAffinity
fun glyph_ligature_weights{n,c,d:nat}{k:pos | 4*k <= c; 4*k <= d}(m: !GlyphMetadata,s: !GlyphStorage(n),nodes: !BufN(c),count: int(k),weights: !BufN(d)): void
fun glyph_ligature_bind{n,c,d:nat}{k:pos | 4*k <= c; 4*k <= d}(s: !GlyphStorage(n),meta: GlyphRunMeta,nodes: !BufN(c),weights: !BufN(d),count: int(k)): bool
fun glyph_ligature_merge{n,c,d:nat}{k:pos | 4*k <= c; 4*k <= d}(s: !GlyphStorage(n),meta: GlyphRunMeta,nodes: !BufN(c),weights: !BufN(d),count: int(k),
  glyph: int,kind: GlyphLigatureKind): GlyphLigatureMerge
fun glyph_ligature_step{n,k,c,d:nat}(b: !Buf,t: !OtLigationTables(k,k),m: !GlyphMetadata,s: !GlyphStorage(n),meta: &GlyphRunMeta >> _,
  f: OtLookupFlags,set: int,selection: GlyphSelection,node: int,glyphs: !Buf,nodes: !BufN(c),weights: !BufN(d),remaining: &int >> _): GlyphLigatureStep
fun glyph_ligature_walk{n,k,c,d:nat}(b: !Buf,t: !OtLigationTables(k,k),m: !GlyphMetadata,s: !GlyphStorage(n),meta: &GlyphRunMeta >> _,
  f: OtLookupFlags,set: int,selection: GlyphSelection,glyphs: !Buf,nodes: !BufN(c),weights: !BufN(d),
  visited: &int >> _,matches: &int >> _): GlyphPassStatus
fun glyph_ligature_apply{n,k:nat}(b: !Buf,t: !OtLigationTables(k,k),maximum: int,m: !GlyphMetadata,
  phase: GlyphRunPhase(1),meta: GlyphRunMeta,s: GlyphStorage(n),f: OtLookupFlags,set: int,selection: GlyphSelection): GlyphPassResult(1)
fun glyph_ligature_check(m: !GlyphMetadata,meta: GlyphRunMeta,glyphs: int,f: OtLookupFlags,set: int,count: int): GlyphPassStatus
