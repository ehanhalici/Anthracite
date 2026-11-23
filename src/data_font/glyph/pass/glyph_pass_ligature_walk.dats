#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
fun selected{n:nat}(b: !Buf,m: !GlyphMetadata,s: !GlyphStorage(n),node: GlyphNode(n),f: OtLookupFlags,set: int,selection: GlyphSelection): bool = let
  val core=glyph_storage_core(s,node)
in glyph_pass_selected(selection,core.mask) andalso glyph_metadata_allows_core(b,m,f,set,core) end
fun step{n,j,c,d:nat}(b: !Buf,t: !OtLigationTables(j,j),m: !GlyphMetadata,s: !GlyphStorage(n),meta: &GlyphRunMeta >> _,
  f: OtLookupFlags,set: int,selection: GlyphSelection,node: GlyphNode(n),glyphs: !BufN(c),nodes: !BufN(c),weights: !BufN(d),remaining: &int >> _): GlyphLigatureStep(n) =
  if selected(b,m,s,node,f,set,selection) then glyph_ligature_step(b,t,m,s,meta,f,set,selection,node,glyphs,nodes,weights,remaining)
  else let val links=glyph_storage_links(s,node) in @{next=links.next,matched=false,status=GlyphPassApplied()} end
fun walk{n,j,k,c,d:nat} .<k>. (left: int(k),b: !Buf,t: !OtLigationTables(j,j),m: !GlyphMetadata,s: !GlyphStorage(n),meta: &GlyphRunMeta >> _,
  f: OtLookupFlags,set: int,selection: GlyphSelection,node: GlyphLink(n),glyphs: !BufN(c),nodes: !BufN(c),weights: !BufN(d),
  remaining: &int >> _,visited: &int >> _,matches: &int >> _): GlyphPassStatus =
  if node < 0 then GlyphPassApplied() else if left = 0 then GlyphPassReference()
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => GlyphPassReference()
  | ~GlyphNodeAt(at) => if ile(remaining,0) then GlyphPassCapacity() else let
    val ()=remaining := isub(remaining,1)
    val result=step(b,t,m,s,meta,f,set,selection,at,glyphs,nodes,weights,remaining)
    val ()=visited := iadd(visited,1) and ()=matches := iadd(matches,if result.matched then 1 else 0)
  in case+ result.status of | GlyphPassApplied() => walk(left-1,b,t,m,s,meta,f,set,selection,result.next,glyphs,nodes,weights,remaining,visited,matches)
    | GlyphPassDomain() => result.status | GlyphPassReference() => result.status | GlyphPassCapacity() => result.status end
implement glyph_ligature_walk(b,t,m,s,meta,f,set,selection,glyphs,nodes,weights,visited,matches) = let var remaining: int=GLYPH_WORK_BUDGET
val live=airlock_int(meta.live)
in if live < 0 then let val ()=println! ("event=glyph_ligature_walk status=rejected reason=negative_live_count") in GlyphPassReference() end
  else case+ glyph_storage_link(s,meta.head) of
  | ~GlyphLinkEnd() => walk(live,b,t,m,s,meta,f,set,selection,~1,glyphs,nodes,weights,remaining,visited,matches)
  | ~GlyphLinkAt(first) => walk(live,b,t,m,s,meta,f,set,selection,first,glyphs,nodes,weights,remaining,visited,matches)
  | ~GlyphLinkBad() => GlyphPassReference() end
