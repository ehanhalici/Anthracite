#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_graph_types.sats"
staload "data_font/glyph/position/glyph_position_graph.sats"
fun walk{n,r:nat} .<r>. (left: int(r),s: !GlyphStorage(n),meta: GlyphRunMeta,
  cache: !GlyphPositionCache(n),g: !GlyphPositionGraph(n),d: GlyphPositionDirection,node: GlyphLink(n),
  pen: GlyphPositionOrigin): GlyphPositionStatus =
  if node < 0 then PositionReady()
  else if left = 0 then PositionReference()
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => PositionReference()
  | ~GlyphNodeAt(at) => let
    val p=glyph_position_cache_get(cache,at)
    val next: GlyphPositionOrigin= @{x=pen.x+g0int2int_int_llint(p.xAdvance),y=pen.y+g0int2int_int_llint(p.yAdvance)}
    val origin=case+ d of | PositionLTR() => pen | PositionRTL() => next
    val ()=glyph_position_graph_set_origin(g,at,origin)
    val links=glyph_storage_links(s,at)
  in walk(left-1,s,meta,cache,g,d,links.next,next) end
implement glyph_position_graph_prefix(s,meta,c,g,d) = let val live=airlock_int(meta.live) in
  if live < 0 then glyph_position_live_rejected("glyph_position_graph_prefix") else case+ glyph_storage_link(s,meta.head) of
  | ~GlyphLinkEnd() => walk(live,s,meta,c,g,d,~1,@{x=0LL,y=0LL})
  | ~GlyphLinkAt(first) => walk(live,s,meta,c,g,d,first,@{x=0LL,y=0LL})
  | ~GlyphLinkBad() => PositionReference() end
