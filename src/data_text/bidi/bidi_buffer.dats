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

fun fill{a,b,m,t,k,s:nat | t <= a; t <= b; 4*t <= m; s+t <= k}{n,i:nat | i+n <= t} .<n>. (
  n: int(n), map: !PropertyMap(2), text: !ScalarTextOf(k), original: !BufN(a),
  current: !BufN(b), matching: !BufN(m), i: int(i), start: int(s), size: int(t)
): void =
  if n = 0 then () else let
    val kind = property_value(map,scalar_value_at(text,start+i))
    val () = bufn_set(original,i,kind)
    val () = bufn_set(current,i,kind)
    val () = bufn_set32(matching,i,~1)
  in fill(n-1,map,text,original,current,matching,i+1,start,size) end

(* n scalars from start on: the caller guarantees start + n <= the scalar count. *)
fun make_work {k,s,n:nat | s+n <= k}(map: !PropertyMap(2), text: !ScalarTextOf(k), start: int(s), n: int(n)): BidiWorkOf(n) = let
  val [a:int] original = alloc(n)
  val [b:int] current = alloc(n)
  val [c:int] levels = alloc(n)
  val [m:int] matching = alloc(4*n)
  val () = fill(n,map,text,original,current,matching,0,start,n)
in BidiWork(original,current,levels,matching,n,start) end

implement bidi_make(map,text) = make_work(map,text,0,scalar_count(text))

implement bidi_make_range(map,text,start,finish) =
  let val s=airlock_int(start) val f=airlock_int(finish) in
    if s < 0 then WorkRejected() else if f < s then WorkRejected() else if f > scalar_count(text) then WorkRejected()
    else WorkMade(make_work(map,text,s,f-s)) end

implement bidi_count(work) = let val+ BidiWork(original,current,levels,matching,n,start) = work in n end
implement bidi_work_ix(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
in airlock_below(i,n) end

implement bidi_original_at(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
in bidi_class_of(bufn_get(original,i)) end
implement bidi_current_at(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
in bidi_class_of(bufn_get(current,i)) end
implement bidi_set_class_at(work,i,kind) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
in bufn_set(current,i,bidi_class_code(kind)) end
implement bidi_level_at(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
in bufn_get(levels,i) end
implement bidi_set_level_at(work,i,level) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
in bufn_set(levels,i,level) end
implement bidi_match_at(work,i) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
in bufn_get32(matching,i) end
implement bidi_set_match_at(work,left,right) = let
  val+ BidiWork(original,current,levels,matching,n,start) = work
  val () = bufn_set32(matching,left,right)
in bufn_set32(matching,right,left) end

implement bidi_original(work,i) = bidi_original_at(work,bidi_work_ix(work,i))
implement bidi_current(work,i) = bidi_current_at(work,bidi_work_ix(work,i))
implement bidi_set_class(work,i,kind) = bidi_set_class_at(work,bidi_work_ix(work,i),kind)
implement bidi_level(work,i) = bidi_level_at(work,bidi_work_ix(work,i))
implement bidi_set_level(work,i,level) = bidi_set_level_at(work,bidi_work_ix(work,i),level)
implement bidi_match(work,i) = bidi_match_at(work,bidi_work_ix(work,i))
implement bidi_set_match(work,left,right) = bidi_set_match_at(work,bidi_work_ix(work,left),bidi_work_ix(work,right))

implement bidi_dispose(work) = let
  val+ ~BidiWork(original,current,levels,matching,n,start) = work
  val () = bufn_free(original)
  val () = bufn_free(current)
  val () = bufn_free(levels)
in bufn_free(matching) end

implement bidi_source_index(work,i) = let val+ BidiWork(original,current,levels,matching,n,start) = work in iadd(start,i) end
