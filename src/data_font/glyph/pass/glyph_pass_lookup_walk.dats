#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"
staload "data_font/glyph/pass/glyph_pass_lookup_work.sats"
(* A list that does not end at -1 within meta.live hops, or a node outside the run, is rejected as GlyphPassReference. *)
fun broken(): GlyphPassWalk = @{status=GlyphPassReference(),matches=0}
fun live_rejected(): GlyphPassWalk = let val ()=println! ("event=glyph_pass_lookup status=rejected reason=negative_live_count") in broken() end
fun replace{n:nat}(b: !Buf,t: !OtSingleLookup,s: !GlyphStorage(n),node: GlyphNode(n),core: GlyphCore): int = let
  val result=ot_single_lookup_query(b,t,core.glyph)
in if not(result.matched) then 0 else let
  val ()=glyph_storage_set_core(s,node,glyph_run_new_glyph(core,result.glyph))
in 1 end end
fun eligible(b: !Buf,m: !GlyphMetadata,h: OtSingleHeader,selection: GlyphSelection,core: GlyphCore): bool =
  glyph_pass_selected(selection,core.mask) andalso glyph_metadata_allows_core(b,m,h.flags,h.markSet,core)
fun walk{n,k:nat} .<k>. (left: int(k),b: !Buf,t: !OtSingleLookup,m: !GlyphMetadata,s: !GlyphStorage(n),
  meta: GlyphRunMeta,h: OtSingleHeader,selection: GlyphSelection,node: GlyphLink(n),matches: int): GlyphPassWalk =
  if left = 0 then (if node < 0 then @{status=GlyphPassApplied(),matches=matches} else broken())
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => broken()
  | ~GlyphNodeAt(at) => let
    val core=glyph_storage_core(s,at) and links=glyph_storage_links(s,at)
    val matched=if eligible(b,m,h,selection,core) then replace(b,t,s,at,core) else 0
  in walk(left-1,b,t,m,s,meta,h,selection,links.next,iadd(matches,matched)) end
implement glyph_pass_lookup_walk(b,t,m,s,meta,selection) = let val h=ot_single_lookup_header(t) val live=airlock_int(meta.live) in
  if live < 0 then live_rejected() else case+ glyph_storage_link(s,meta.head) of
  | ~GlyphLinkEnd() => walk(live,b,t,m,s,meta,h,selection,~1,0)
  | ~GlyphLinkAt(first) => walk(live,b,t,m,s,meta,h,selection,first,0)
  | ~GlyphLinkBad() => broken() end
