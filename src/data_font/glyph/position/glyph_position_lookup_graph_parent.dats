#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
fun accepted{n:nat}(b: !Buf,p: !OtPositionPayload,m: !GlyphMetadata,s: !GlyphStorage(n),core: GlyphCore,previous: GlyphLink(n)): bool = case+ p of
  | PositionPayloadBase(t) => glyph_position_mark_base_accept(m,s,core,previous) orelse gpos_mark_matrix_target(b,t,core.glyph)
  | PositionPayloadLigature(t) => not(core.multiplied) orelse ieq(core.component,0) orelse igt(gpos_mark_ligature_components(b,t,core.glyph),0)
  | PositionPayloadVacant() => false | PositionPayloadSingle(t) => false
  | PositionPayloadPair(t) => false | PositionPayloadCursive(t) => false | PositionPayloadMark(t) => false
fun walk{n,r:nat} .<r>. (left: int(r),b: !Buf,p: !OtPositionPayload,m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  node: GlyphLink(n),parents: !GlyphPositionParents(n),remaining: &int >> _): GlyphMarkParent =
  if node < 0 then @{status=PositionReady(),node= ~1}
  else if left = 0 then @{status=PositionReference(),node= ~1}
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => @{status=PositionReference(),node= ~1}
  | ~GlyphNodeAt(at) => if ile(remaining,0) then @{status=PositionCapacity(),node= ~1} else let
    val ()=remaining := isub(remaining,1)
    val core=glyph_storage_core(s,at) and links=glyph_storage_links(s,at)
  in if accepted(b,p,m,s,core,links.previous) then @{status=PositionReady(),node=node}
    else walk(left-1,b,p,m,s,meta,glyph_position_parents_get(parents,at),parents,remaining) end
fun required(p: !OtPositionPayload): bool = case+ p of | PositionPayloadBase(t) => true | PositionPayloadLigature(t) => true
  | PositionPayloadVacant() => false | PositionPayloadSingle(t) => false | PositionPayloadPair(t) => false
  | PositionPayloadCursive(t) => false | PositionPayloadMark(t) => false
implement glyph_position_lookup_graph_parent(b,p,m,s,meta,node,parents,remaining) =
  if not(required(p)) then @{status=PositionReady(),node= ~1}
  else let val live=airlock_int(meta.live) in
    if live < 0 then let val ()=glyph_position_live_log("glyph_position_lookup_graph_parent") in @{status=PositionReference(),node= ~1} end
    else walk(live,b,p,m,s,meta,glyph_position_parents_get(parents,node),parents,remaining) end
