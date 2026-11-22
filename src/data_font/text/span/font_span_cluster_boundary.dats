#include "data_font/text/span/font_span_internal.hats"
staload "data_font/text/span/private/font_span_partition.sats"
fun boundary{n:nat} .<n>. (left: int(n),a: !NativeTextAnalysis,index: int): int =
  if left = 0 then index else if native_text_analysis_grapheme(a,index) then index
  else boundary(left-1,a,iadd(index,1))
(* A start with no room before the limit has no cluster: the finish is the start itself, which the caller reports as a
   broken analysis (a finish that does not advance). *)
implement font_span_cluster_finish(a,start,limit) = let val room=isub(limit,iadd(start,1))
in if ige(room,0) then boundary(airlock_nat(room),a,iadd(start,1)) else start end
