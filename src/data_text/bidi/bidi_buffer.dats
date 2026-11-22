#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_types.sats"
#include "data_text/unicode/buf_slot.hats"

fun fill{a,b,m,t:nat | t <= a; t <= b; 4*t <= m}{n,i:nat | i+n <= t} .<n>. (
  n: int(n), map: !PropertyMap(2), text: !ScalarText, original: !BufN(a),
  current: !BufN(b), matching: !BufN(m), i: int(i), start: int, size: int(t)
): void =
  if n = 0 then () else let
    val kind = property_value(map,scalar_value(text,iadd(start,i)))
    val () = bufn_set(original,i,kind)
    val () = bufn_set(current,i,kind)
    val () = bufn_set32(matching,i,~1)
  in fill(n-1,map,text,original,current,matching,i+1,start,size) end

(* invariant: paragraph ranges satisfy 0 <= start <= finish <= scalar count *)
fun bidi_invalid_range(): BidiWork = anth_die_box()

implement bidi_make(map,text) = bidi_make_range(map,text,0,scalar_count(text))

implement bidi_make_range(map,text,start,finish) =
  if ilt(start,0) orelse ilt(finish,start) orelse igt(finish,scalar_count(text)) then bidi_invalid_range()
  else let
  val n = airlock_nat(isub(finish,start))
  val [a:int] original = alloc(n)
  val [b:int] current = alloc(n)
  val [c:int] levels = alloc(n)
  val [m:int] matching = alloc(4*n)
  val () = fill(n,map,text,original,current,matching,0,start,n)
in BidiWork(original,current,levels,matching,n,start) end

implement bidi_count(work) = let val+ BidiWork(original,current,levels,matching,n,start) = work in n end
implement bidi_original(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
  val k = slot_check(i,n)
in if k >= 0 then bidi_class_of(bufn_get(original,k)) else anth_die_box() end
implement bidi_current(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
  val k = slot_check(i,n)
in if k >= 0 then bidi_class_of(bufn_get(current,k)) else anth_die_box() end
implement bidi_set_class(work,i,kind) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
  val k = slot_check(i,n)
in if k >= 0 then bufn_set(current,k,bidi_class_code(kind)) else anth_die_void() end
implement bidi_level(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
  val k = slot_check(i,n)
in if k >= 0 then bufn_get(levels,k) else anth_die_int() end
implement bidi_set_level(work,i,level) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
  val k = slot_check(i,n)
in if k >= 0 then bufn_set(levels,k,level) else anth_die_void() end
implement bidi_match(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(matching,k) else anth_die_int() end
implement bidi_set_match(work,left,right) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
  val l = slot_check(left,n)
  val r = slot_check(right,n)
in if l >= 0 then (if r >= 0 then let
    val () = bufn_set32(matching,l,right)
  in bufn_set32(matching,r,left) end else anth_die_void()) else anth_die_void() end

implement bidi_dispose(work) = let
  val+ ~BidiWork(original,current,levels,matching,n,start) = work
  val () = bufn_free(original)
  val () = bufn_free(current)
  val () = bufn_free(levels)
in bufn_free(matching) end

implement bidi_source_index(work,i) = let val+ BidiWork(original,current,levels,matching,n,start) = work in iadd(start,i) end
