#include "data_font/native/text/native_text_context_internal.hats"
fun before(bidi: !BidiDocument,index: int,current: ArabicBoundary): ArabicBoundary =
  if ieq(index,0) then BoundaryNone() else
  if ige(index,bidi_document_paragraph_end(bidi,isub(index,1))) then BoundaryNone() else current
(* left scalars remain after index, and index + left < n: every slot written is proven below n. *)
fun walk{k,m,n,i:nat | i+m < n; i+m <= k} .<m>. (left: int(m),map: !PropertyMap(3),text: !ScalarTextOf(k),bidi: !BidiDocument,
  contexts: !NativeTextContextsOf(n),index: int(i),current: ArabicBoundary): void = let
  val boundary=before(bidi,index,current)
  val ()=native_context_set_before(contexts,index,boundary)
in if left = 0 then () else let val next=native_context_next(map,scalar_value_at(text,index),boundary)
  in walk(left-1,map,text,bidi,contexts,index+1,next) end end
(* The scalar count is parsed once against the slot count (count + 1 slots). *)
implement native_context_before(map,text,bidi,contexts) = let val+ NativeTextContexts(before,after,n)=contexts
  val count=scalar_count(text)
in if count < n then let val ()=walk(count,map,text,bidi,contexts,0,BoundaryNone()) in true end else false end
