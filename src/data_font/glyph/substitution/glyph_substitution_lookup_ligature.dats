#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"
fun stepped{nb:nat}{n,c,d,j:nat}{gm:nat | gm <= nb}(b: !BufN(nb),h: OtLookupInfo(1),t: !OtLigationTables(j,j),m: !GlyphMetadataOf(gm),s: !GlyphStorage(n),meta: &GlyphRunMeta >> _,
  o: GlyphSubstitutionOptions,node: int,glyphs: !BufN(c),nodes: !BufN(c),weights: !BufN(d),remaining: &int >> int): GlyphSubstitutionStep =
  case+ glyph_storage_node(s,node) of
  | ~GlyphNodeAbsent() => glyph_substitution_fault(GlyphPassReference())
  | ~GlyphNodeAt(at) => let
    val r=glyph_ligature_step(b,t,m,s,meta,h.flags,h.markSet,o.selection,at,glyphs,nodes,weights,remaining)
  in glyph_substitution_done(r.status,r.next,r.matched,@{node= ~1,first=0,added=0}) end
fun apply{nb:nat}{n,c,d:nat}{gm:nat | gm <= nb}(b: !BufN(nb),h: OtLookupInfo(1),t: !OtLigationTables(n,n),m: !GlyphMetadataOf(gm),
  run: &GlyphRun(1) >> GlyphRun(1),o: GlyphSubstitutionOptions,node: int,glyphs: !BufN(c),nodes: !BufN(c),
  weights: !BufN(d),remaining: &int >> int): GlyphSubstitutionStep = let
  val+ @GlyphRun(phase,meta,s)=run
  val r=stepped(b,h,t,m,s,meta,o,node,glyphs,nodes,weights,remaining)
  prval ()=fold@(run)
in r end
implement glyph_substitution_ligature(b,e,m,run,o,node,glyphs,nodes,weights,remaining) = case+ e of
  | SubstitutionGraphLigature(h,t) => let val+ OtLigationLookup(info,count,maximum,tables)=t
    in apply(b,info,tables,m,run,o,node,glyphs,nodes,weights,remaining) end
  | SubstitutionGraphVacant() => glyph_substitution_fault(GlyphPassReference())
  | SubstitutionGraphSingle(h,t) => glyph_substitution_fault(GlyphPassReference())
  | SubstitutionGraphMultiple(h,t) => glyph_substitution_fault(GlyphPassReference())
  | SubstitutionGraphAlternate(h,t) => glyph_substitution_fault(GlyphPassReference())
  | SubstitutionGraphReverse(h,t) => glyph_substitution_fault(GlyphPassReference())
  | SubstitutionGraphContext(h,t) => glyph_substitution_fault(GlyphPassReference())
