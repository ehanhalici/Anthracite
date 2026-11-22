#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
implement glyph_position_lookup_graph_event_fault(status) = @{kind=GraphFault(),depth=0,result= @{status=status,next= ~1,matched=false}}
implement glyph_position_lookup_graph_event_continue(depth) =
  @{kind=GraphContinue(),depth=depth,result= @{status=PositionReady(),next= ~1,matched=false}}
fun cleared(stack: !GlyphPositionLookupGraphStack,active: !Buf,used: int,depth: int,result: GlyphPairStep): GlyphPositionLookupGraphEvent =
  case+ glyph_position_lookup_graph_stack_get(stack,depth) of
  | ~GraphFrameMissing() => glyph_position_lookup_graph_event_fault(PositionReference())
  | ~GraphFrameFound(frame) => let val ()=buf_set32(active,iadd(imul(frame.lookup,used),frame.node),0) in
    if ieq(depth,0) then @{kind=GraphReturned(),depth=0,result=result}
    else glyph_position_lookup_graph_event_continue(isub(depth,1)) end
implement glyph_position_lookup_graph_event_done(stack,active,used,depth,result) = cleared(stack,active,used,depth,result)
