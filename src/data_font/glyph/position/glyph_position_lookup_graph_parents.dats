#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
fun pick{n:nat}(keep: bool,at: GlyphNode(n),previous: GlyphLink(n)): GlyphLink(n) = if keep then at else previous
fun walk{n,r:nat} .<r>. (left: int(r),m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  selection: GlyphSelection,parents: !GlyphPositionParents(n),node: GlyphLink(n),previous: GlyphLink(n)): GlyphPositionStatus =
  if node < 0 then PositionReady() else if left = 0 then PositionReference()
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => PositionReference()
  | ~GlyphNodeAt(at) => let
    val core=glyph_storage_core(s,at) and links=glyph_storage_links(s,at)
    val ()=glyph_position_parents_set(parents,at,previous)
    val keep=not(glyph_position_is_mark(m,core)) andalso glyph_pass_selected(selection,core.mask)
  in walk(left-1,m,s,meta,selection,parents,links.next,pick{n}(keep,at,previous)) end
implement glyph_position_lookup_graph_parents(m,s,meta,selection,parents) = let val live=airlock_int(meta.live) in
  if live < 0 then glyph_position_live_rejected("glyph_position_lookup_graph_parents") else case+ glyph_storage_link(s,meta.head) of
  | ~GlyphLinkEnd() => walk(live,m,s,meta,selection,parents,~1,~1)
  | ~GlyphLinkAt(first) => walk(live,m,s,meta,selection,parents,first,~1)
  | ~GlyphLinkBad() => PositionReference() end
