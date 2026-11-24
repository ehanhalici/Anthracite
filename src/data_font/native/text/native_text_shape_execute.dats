#include "data_font/native/text/native_text_shape_internal.hats"
fun shaped{nb:nat}(b: !BufN(nb),info: SfntInfo,cache: !NativeShapeCache,plan: !NativeShapePlan,data: !NativeShapeData,
  text: !NativeShapeText,context: ArabicContext,scale: NativeShapeScale): NativeItemShapeRead =
  case+ native_shape_run(b,info,cache,plan,data,text,context,scale) of
  | ~NativeShapeRejected(e) => NativeItemRunError(e) | ~NativeShapeAccepted(run) => NativeItemShaped(run)
fun planned{nb:nat}(b: !BufN(nb),info: SfntInfo,cache: !NativeShapeCache,assets: !NativeTextAssets,a: !NativeTextAnalysis,
  contexts: !NativeTextContexts,item: NativeTextItem,plan: !NativeShapePlan,scale: NativeShapeScale): NativeItemShapeRead = let
  val+ NativeTextAssets(aux,words,lines,east)=assets val+ NativeTextAux(base,s,bidi,brackets,mirrors)=aux
  val+ NativeTextBase(data,n,mcm)=base val+ NativeTextAnalysis(source,doc,scripts,breaks,graphemes,source_length)=a
in case+ native_shape_text_parse_range(b,info,plan,n,mcm,source,item.start,item.finish) of
  | ~NativeTextRejected(e) => NativeItemTextError(e)
  | ~NativeTextAccepted(text) => (case+ native_text_context_at(contexts,item.start,item.finish) of
    | ~None_vt() => let val ()=native_shape_text_dispose(text)
      in NativeItemTextError(@{reason=NormSourceReason(),detail=item.start}) end
    | ~Some_vt(context) => let val result=shaped(b,info,cache,plan,data,text,context,scale)
      val ()=native_shape_text_dispose(text)
    in result end) end
(* The wrapper of the query path: the image is indexed once for the text composition and the shaping run. *)
implement native_item_shape_planned(b,info,cache,assets,a,contexts,item,plan,scale) = let
  val () = buf_index_borrow(b)
  val r = planned(b,info,cache,assets,a,contexts,item,plan,scale)
  val () = buf_unindex_borrow(b)
in r end
