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
fun replace{n:nat}(b: !Buf,t: !OtSequenceLookup(3),s: !GlyphStorage(n),node: int,core: GlyphCore,choice: int): int = let
  val result=ot_alternate_lookup_query(b,t,core.glyph,choice)
in if not(result.matched) then 0 else let
  val ()=glyph_storage_set_core(s,node,glyph_run_new_glyph(core,result.glyph))
in 1 end end
fun walk{n,k:nat} .<k>. (left: int(k),b: !Buf,t: !OtSequenceLookup(3),m: !GlyphMetadata,s: !GlyphStorage(n),
  meta: GlyphRunMeta,h: OtLookupInfo(1),selection: GlyphSelection,choice: int,node: int,matches: int): GlyphPassWalk =
  if left = 0 then (if ieq(node,~1) then @{status=GlyphPassApplied(),matches=matches} else broken())
  else if not(glyph_run_node(s,meta,node)) then broken() else let
    val core=glyph_storage_core(s,node) and links=glyph_storage_links(s,node)
    val matched=if glyph_pass_sequence_eligible(b,m,h,selection,core) then replace(b,t,s,node,core,choice) else 0
  in walk(left-1,b,t,m,s,meta,h,selection,choice,links.next,iadd(matches,matched)) end
implement glyph_pass_alternate_walk(b,t,m,s,meta,selection,choice) =
  if ile(choice,0) then @{status=GlyphPassApplied(),matches=0} else walk(airlock_nat(meta.live),b,t,m,s,meta,ot_sequence_lookup_header(t),selection,choice,meta.head,0)
