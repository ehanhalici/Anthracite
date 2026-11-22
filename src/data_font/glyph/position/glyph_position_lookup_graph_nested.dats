#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
(* Every step spends one unit of remaining: the budget is the measure. *)
fun walk{n,f:nat} .<f>. (left: int(f),b: !Buf,g: !OtPositionGraph,m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  scale: GlyphScale,c: !GlyphPositionCache(n),selection: GlyphSelection,d: GlyphPositionDirection,
  parents: !GlyphPositionParents(n),w: !GlyphContextWindow,stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,map: !GlyphPositionLookupGraphMap,
  active: !Buf,depth: int,remaining: &int >> _): GlyphPairStep =
  if left = 0 then @{status=PositionCapacity(),next= ~1,matched=false}
  else if ile(remaining,0) then @{status=PositionCapacity(),next= ~1,matched=false}
  else let
    val ()=remaining := isub(remaining,1)
    val event=glyph_position_lookup_graph_transition(b,g,m,s,meta,scale,c,selection,d,parents,w,stack,map,active,depth,remaining)
  in case+ event.kind of | GraphReturned() => event.result | GraphFault() => event.result
    | GraphContinue() => walk(left-1,b,g,m,s,meta,scale,c,selection,d,parents,w,stack,map,active,event.depth,remaining) end
implement glyph_position_lookup_graph_nested(b,g,m,s,meta,scale,c,selection,d,lookup,node,parents,w,stack,map,active,remaining) = let
  val ok=glyph_position_lookup_graph_stack_set(stack,0,glyph_position_lookup_graph_enter(lookup,node))
in if ok then walk(airlock_nat(imax(0,remaining)),b,g,m,s,meta,scale,c,selection,d,parents,w,stack,map,active,0,remaining)
  else @{status=PositionReference(),next= ~1,matched=false} end
