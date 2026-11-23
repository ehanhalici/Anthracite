#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"
staload "data_font/glyph/pass/glyph_pass_sequence_work.sats"
(* A list that does not end at -1 within meta.live hops, or a node outside the run, is rejected as GlyphPassReference. *)
fun broken(): GlyphPassWalk = @{status=GlyphPassReference(),matches=0}
fun live_rejected(): GlyphPassWalk = let val ()=println! ("event=glyph_pass_alternate status=rejected reason=negative_live_count") in broken() end
fun replace{n:nat}(b: !Buf,t: !OtSequenceLookup(3),s: !GlyphStorage(n),node: GlyphNode(n),core: GlyphCore,choice: int): int = let
  val result=ot_alternate_lookup_query(b,t,core.glyph,choice)
in if not(result.matched) then 0 else let
  val ()=glyph_storage_set_core(s,node,glyph_run_new_glyph(core,result.glyph))
in 1 end end
fun walk{n,k:nat} .<k>. (left: int(k),b: !Buf,t: !OtSequenceLookup(3),m: !GlyphMetadata,s: !GlyphStorage(n),
  meta: GlyphRunMeta,h: OtLookupInfo(1),selection: GlyphSelection,choice: int,node: GlyphLink(n),matches: int): GlyphPassWalk =
  if left = 0 then (if node < 0 then @{status=GlyphPassApplied(),matches=matches} else broken())
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => broken()
  | ~GlyphNodeAt(at) => let
    val core=glyph_storage_core(s,at) and links=glyph_storage_links(s,at)
    val matched=if glyph_pass_sequence_eligible(b,m,h,selection,core) then replace(b,t,s,at,core,choice) else 0
  in walk(left-1,b,t,m,s,meta,h,selection,choice,links.next,iadd(matches,matched)) end
fun entry{n:nat}(b: !Buf,t: !OtSequenceLookup(3),m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  selection: GlyphSelection,choice: int): GlyphPassWalk = let val h=ot_sequence_lookup_header(t) val live=airlock_int(meta.live) in
  if live < 0 then live_rejected() else case+ glyph_storage_link(s,meta.head) of
  | ~GlyphLinkEnd() => walk(live,b,t,m,s,meta,h,selection,choice,~1,0)
  | ~GlyphLinkAt(first) => walk(live,b,t,m,s,meta,h,selection,choice,first,0)
  | ~GlyphLinkBad() => broken() end
implement glyph_pass_alternate_walk(b,t,m,s,meta,selection,choice) =
  if ile(choice,0) then @{status=GlyphPassApplied(),matches=0} else entry(b,t,m,s,meta,selection,choice)
