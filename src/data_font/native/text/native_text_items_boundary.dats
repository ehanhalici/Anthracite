#include "data_font/native/text/native_text_items_internal.hats"
fun changed(a: !NativeTextAnalysis,index: int,level: int,script: ScriptCode): bool = let
  val next=native_text_analysis_script(a,index)
in ine(native_text_analysis_level(a,index),level) orelse ine(next.code,script.code) end
fun finish{k:nat} .<k>. (left: int(k),a: !NativeTextAnalysis,index: int,
  limit: int,paragraph: int,level: int,script: ScriptCode): int =
  if left = 0 then limit
  else if native_text_analysis_grapheme(a,index) andalso
    (ige(index,paragraph) orelse changed(a,index,level,script)) then index
  else finish(left-1,a,iadd(index,1),limit,paragraph,level,script)
implement native_text_item_finish(a,start) = let
  val+ NativeTextAnalysis(text,bidi,scripts,breaks,graphemes,source_length)=a
  val limit=scalar_count(text) val paragraph=bidi_document_paragraph_end(bidi,start)
  val level=native_text_analysis_level(a,start) val script=native_text_analysis_script(a,start)
in finish(airlock_nat(imax(0,isub(limit,iadd(start,1)))),a,iadd(start,1),limit,paragraph,level,script) end
