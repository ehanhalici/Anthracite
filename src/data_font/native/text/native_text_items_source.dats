#include "data_font/native/text/native_text_items_internal.hats"
typedef SourceEnvelope = @{start=int,finish=int}
fun envelope{k:nat} .<k>. (left: int(k),text: !ScalarText,index: int,
  span: SourceEnvelope): SourceEnvelope =
  if left = 0 then span else let
    val first=scalar_start(text,index) and last=scalar_end(text,index)
    val next: SourceEnvelope= @{start=imin(span.start,first),finish=imax(span.finish,last)}
  in envelope(left-1,text,iadd(index,1),next) end
implement native_text_item_read(a,start,finish) = let
  val+ NativeTextAnalysis(text,bidi,scripts,breaks,graphemes,source_length)=a
  val span=envelope(airlock_nat(imax(0,isub(finish,start))),text,start,@{start=scalar_start(text,start),finish=scalar_end(text,start)})
in @{start=start,finish=finish,sourceStart=span.start,sourceEnd=span.finish,
  level=native_text_analysis_level(a,start),script=native_text_analysis_script(a,start)} end
implement native_text_item_direction(item) =
  if ieq(imod(item.level,2),0) then ShapeLTR() else ShapeRTL()
