#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
(* Tail recursive: done covers the i slots already written, rest the n-i left. *)
fun initialize{l:addr}{i,n:nat | i <= n} .<n-i>. (
  done: array_v(VisualParagraphSlot,l,i), rest: array_v(VisualParagraphSlot?,l+i*sizeof(VisualParagraphSlot),n-i)
| p: ptr(l+i*sizeof(VisualParagraphSlot)), i: int(i), n: int(n)): (array_v(VisualParagraphSlot,l,n) | void) =
  if i >= n then let prval ()=array_v_unnil(rest) in (done | ()) end else let
    prval (head,tail)=array_v_uncons(rest)
    val ()=ptr_set<VisualParagraphSlot>(head | p,None_vt())
    prval done=array_v_extend(done,head)
  in initialize(done,tail | ptr_add<VisualParagraphSlot>(p,1),i+1,n) end
implement visual_paragraphs_make(count) = let val n=airlock_nat(imax(0,count))
  val (pf,gc | p)=array_ptr_alloc<VisualParagraphSlot>(i2sz(n)) val (ready | ())=initialize(array_v_nil(),pf | p,0,n)
in VisualParagraphs(ready,gc | p,n,0LL) end
implement visual_paragraph_dispose(paragraph) = let val+ ~VisualParagraph(analysis,base,length,bytes)=paragraph
in native_text_analysis_dispose(analysis) end
fun release(slot: VisualParagraphSlot): void = case+ slot of
  | ~None_vt() => () | ~Some_vt(paragraph) => visual_paragraph_dispose(paragraph)
fun dispose{l:addr}{i,n:nat | i <= n} .<n-i>. (
  done: array_v(VisualParagraphSlot?,l,i), rest: array_v(VisualParagraphSlot,l+i*sizeof(VisualParagraphSlot),n-i)
| p: ptr(l+i*sizeof(VisualParagraphSlot)), i: int(i), n: int(n)): (array_v(VisualParagraphSlot?,l,n) | void) =
  if i >= n then let prval ()=array_v_unnil(rest) in (done | ()) end else let
    prval (head,tail)=array_v_uncons(rest)
    val slot=ptr_get<VisualParagraphSlot>(head | p) val ()=release(slot)
    prval done=array_v_extend(done,head)
  in dispose(done,tail | ptr_add<VisualParagraphSlot>(p,1),i+1,n) end
implement visual_paragraphs_dispose(paragraphs) = let val+ ~VisualParagraphs(pf,gc | p,n,bytes)=paragraphs
  val (uninitialized | ())=dispose(array_v_nil(),pf | p,0,n)
in array_ptr_free(uninitialized,gc | p) end
fun slot_bytes(slot: !VisualParagraphSlot): llint = case+ slot of
  | None_vt() => 0LL | Some_vt(paragraph) => let val+ VisualParagraph(a,b,n,bytes)=paragraph in bytes end
fun take_slot(slot: &VisualParagraphSlot >> _,bytes: &llint >> _): VisualParagraphSlot = let
  val old=slot val ()=bytes := bytes-slot_bytes(old) val ()=slot := None_vt()
in old end
implement visual_paragraphs_take(paragraphs,line) = let val+ @VisualParagraphs(pf,gc | p,n,bytes)=paragraphs
  val result = (if ilt(line, 0) orelse ige(line, n) then None_vt() else let
    val (at,restore | cell)=array_ptr_takeout(pf | p,i2sz(airlock_below(line,n)))
    val r=take_slot(!cell,bytes) prval ()=pf := restore(at)
  in r end): VisualParagraphSlot
  prval ()=fold@(paragraphs)
in result end
fun put_slot(slot: &VisualParagraphSlot >> _,paragraph: VisualParagraph,bytes: &llint >> _): void = let
  val old=slot val ()=bytes := bytes-slot_bytes(old) val ()=release(old)
  val+ VisualParagraph(a,b,n,charge)=paragraph val ()=bytes := bytes+charge
in slot := Some_vt(paragraph) end
implement visual_paragraphs_put(paragraphs,line,paragraph) = let val+ @VisualParagraphs(pf,gc | p,n,bytes)=paragraphs
  val () = if ilt(line, 0) orelse ige(line, n) then visual_paragraph_dispose(paragraph) else let
    val (at,restore | cell)=array_ptr_takeout(pf | p,i2sz(airlock_below(line,n)))
    val ()=put_slot(!cell,paragraph,bytes) prval ()=pf := restore(at)
  in () end
  prval ()=fold@(paragraphs)
in () end
implement visual_paragraph_take(plans,line) = let val+ VisualPlans(pf,gc | p,n,paragraphs,bytes)=plans
in visual_paragraphs_take(paragraphs,line) end
implement visual_paragraph_put(plans,line,paragraph) = let val+ VisualPlans(pf,gc | p,n,paragraphs,bytes)=plans
in visual_paragraphs_put(paragraphs,line,paragraph) end
