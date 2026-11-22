#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_types.sats"
#include "data_text/unicode/buf_view.hats"

fun fill{a,b,m:nat} {n:nat} .<n>. (
  n: int(n), map: !PropertyMap(2), text: !ScalarText, original: !BufN(a),
  current: !BufN(b), matching: !BufN(m), i: int, start: int
): void =
  if n = 0 then () else let
    val kind = property_value(map,scalar_value(text,iadd(start,i)))
    val () = bv_set(original,i,kind)
    val () = bv_set(current,i,kind)
    val () = bv_set32(matching,i,~1)
  in fill(n-1,map,text,original,current,matching,iadd(i,1),start) end

(* invariant: paragraph ranges satisfy 0 <= start <= finish <= scalar count *)
fun bidi_invalid_range(): BidiWork = anth_die_box()

implement bidi_make(map,text) = bidi_make_range(map,text,0,scalar_count(text))

implement bidi_make_range(map,text,start,finish) =
  if ilt(start,0) orelse ilt(finish,start) orelse igt(finish,scalar_count(text)) then bidi_invalid_range()
  else let
  val n = isub(finish,start)
  val [a:int] original = buf_index_open(buf_make(n))
  val [b:int] current = buf_index_open(buf_make(n))
  val levels = buf_make(n)
  val [m:int] matching = buf_index_open(buf_make(imul(n,4)))
  val () = fill(airlock_nat(n),map,text,original,current,matching,0,start)
in BidiWork(buf_index_close(original),buf_index_close(current),levels,buf_index_close(matching),n,start) end

implement bidi_count(work) = let val+ BidiWork(original,current,levels,matching,n,start) = work in n end
implement bidi_original(work,i) = case+ work of
  | @BidiWork(original,current,levels,matching,n,start) => let
      val k = field_get(original,i) prval () = fold@(work) in bidi_class_of(k) end
implement bidi_current(work,i) = case+ work of
  | @BidiWork(original,current,levels,matching,n,start) => let
      val k = field_get(current,i) prval () = fold@(work) in bidi_class_of(k) end
implement bidi_set_class(work,i,kind) = case+ work of
  | @BidiWork(original,current,levels,matching,n,start) => let
      val () = field_set(current,i,bidi_class_code(kind)) in fold@(work) end
implement bidi_level(work,i) = case+ work of
  | @BidiWork(original,current,levels,matching,n,start) => let
      val k = field_get(levels,i) prval () = fold@(work) in k end
implement bidi_set_level(work,i,level) = case+ work of
  | @BidiWork(original,current,levels,matching,n,start) => let
      val () = field_set(levels,i,level) in fold@(work) end
implement bidi_match(work,i) = case+ work of
  | @BidiWork(original,current,levels,matching,n,start) => let
      val k = field_get32(matching,i) prval () = fold@(work) in k end
implement bidi_set_match(work,left,right) = case+ work of
  | @BidiWork(original,current,levels,matching,n,start) => let
      val () = field_set32(matching,left,right)
      val () = field_set32(matching,right,left) in fold@(work) end

implement bidi_dispose(work) = let
  val+ ~BidiWork(original,current,levels,matching,n,start) = work
  val () = buf_free(original)
  val () = buf_free(current)
  val () = buf_free(levels)
in buf_free(matching) end

implement bidi_source_index(work,i) = let val+ BidiWork(original,current,levels,matching,n,start) = work in iadd(start,i) end
