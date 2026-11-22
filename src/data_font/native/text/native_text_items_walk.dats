#include "data_font/native/text/native_text_items_internal.hats"
(* left counts the analysed scalars past index; every item ends strictly past
   its start, so a step that does not advance is a broken analysis (reported as invalid). *)
fun measure{k:nat} .<k>. (left: int(k),a: !NativeTextAnalysis,index: int,count: int): NativeItemsMeasure =
  if left = 0 then @{valid=true,count=count} else let
    val next=native_text_item_finish(a,index)
  in if ile(next,index) then @{valid=false,count=0} else let val step=airlock_pos(isub(next,index)) in
    if step < left then measure(left-step,a,next,iadd(count,1)) else @{valid=true,count=iadd(count,1)} end end
fun fill{k:nat} .<k>. (left: int(k),a: !NativeTextAnalysis,items: !NativeTextItems,
  index: int,row: int): bool =
  if left = 0 then true else let
    val finish=native_text_item_finish(a,index)
    val ()=native_text_items_set(items,row,native_text_item_read(a,index,finish))
  in if ile(finish,index) then false else let val step=airlock_pos(isub(finish,index)) in
    if step < left then fill(left-step,a,items,finish,iadd(row,1)) else true end end
implement native_text_items_measure(a) = measure(airlock_nat(imax(0,native_text_analysis_count(a))),a,0,0)
implement native_text_items_fill(a,items) = fill(airlock_nat(imax(0,native_text_analysis_count(a))),a,items,0,0)
