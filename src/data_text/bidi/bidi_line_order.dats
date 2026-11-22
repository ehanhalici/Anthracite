#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_line.sats"
#include "data_text/unicode/buf_slot.hats"
typedef OrderLevels = @{minimum=int, maximum=int}
(* The output holds m entries (4*m <= c, checked once where it is allocated);
   every index below is proven against m. *)
fun collect {w:nat}{c,m,i,k:nat | 4*(k+m) <= c; i+m <= w} .<m>. (
  m: int(m), work: !BidiWorkOf(w), output: !BufN(c), i: int(i), count: int(k)
): [t:int | k <= t; t <= k+m] int(t) =
  if m = 0 then count
  else if bidi_class_is_removed(bidi_original_at(work,i)) then collect(m-1,work,output,i+1,count)
  else let
    val () = bufn_set32(output,count,i)
  in collect(m-1,work,output,i+1,count+1) end

(* The levels of the stored positions: each one is parsed against the work. *)
fun limits {w:nat}{c,t,i:nat | 4*t <= c; i <= t} .<t-i>. (
  t: int(t), work: !BidiWorkOf(w), output: !BufN(c), i: int(i), state: OrderLevels): OrderLevels =
  if i >= t then state else let
    val level = bidi_level(work,bufn_get32(output,i))
    val minimum = if ieq(imod(level,2),1) then imin(state.minimum,level) else state.minimum
    val next = @{minimum=minimum,maximum=imax(state.maximum,level)}
  in limits(t,work,output,i+1,next) end

fun reverse {c,n,l,r:nat | 4*(l+n) <= c; 4*(r+1) <= c; n <= r+1} .<n>. (
  n: int(n), output: !BufN(c), left: int(l), right: int(r)): void =
  if n = 0 then () else let
    val old = bufn_get32(output,left)
    val () = bufn_set32(output,left,bufn_get32(output,right))
    val () = bufn_set32(output,right,old)
  in if right = 0 then () else reverse(n-1,output,left+1,right-1) end

fun span_end {w:nat}{c,total,i:nat | 4*total <= c; i <= total} .<total-i>. (
  work: !BidiWorkOf(w), output: !BufN(c), i: int(i), total: int(total), level: int
): [j:int | i <= j; j <= total] int(j) =
  if i >= total then i
  else if ilt(bidi_level(work,bufn_get32(output,i)),level) then i
  else span_end(work,output,i+1,total,level)

fun reverse_group {w:nat}{c,total,i:nat | 4*total <= c; i < total} (
  work: !BidiWorkOf(w), output: !BufN(c), i: int(i), total: int(total), level: int
): [j:int | i < j; j <= total] int(j) = let
  val finish = span_end(work,output,i+1,total,level)
  val () = reverse((finish-i)/2,output,i,finish-1)
in finish end

fun reorder_level {w:nat}{c,total,i:nat | 4*total <= c; i <= total} .<total-i>. (
  work: !BidiWorkOf(w), output: !BufN(c), i: int(i), total: int(total), level: int
): void = if i >= total then ()
  else if ilt(bidi_level(work,bufn_get32(output,i)),level) then reorder_level(work,output,i+1,total,level)
  else reorder_level(work,output,reverse_group(work,output,i,total,level),total,level)

fun reorder {w:nat}{c,total,n:nat | 4*total <= c} .<n>. (
  n: int(n), work: !BidiWorkOf(w), output: !BufN(c), total: int(total), level: int
): void = if n = 0 then () else let
  val () = reorder_level(work,output,0,total,level)
in reorder(n-1,work,output,total,isub(level,1)) end

fun order_of{w,c,m:nat | 4*m <= c; m <= w}(work: !BidiWorkOf(w), output: BufN(c), m: int(m)): BidiOrder = let
  val total = collect(m,work,output,0,0)
  val range = limits(total,work,output,0,@{minimum=127,maximum=0})
  val steps = imax(0,iadd(isub(range.maximum,range.minimum),1))
  val () = reorder(airlock_nat(steps),work,output,total,range.maximum)
in BidiOrder(output,total) end

implement bidi_line_order(work,finish) = let
  val [c:int] output = alloc(4*finish)
in order_of(work,output,finish) end

implement bidi_line_whole(work,base) = let
  val n = bidi_count(work)
  val () = bidi_line_reset(work,n,base)
in bidi_line_order(work,n) end

implement bidi_order_count(order) = let val+ BidiOrder(output,total) = order in total end
implement bidi_order_ix(order,i) = let
  val+ BidiOrder(output,total) = order
in airlock_below(i,total) end
implement bidi_order_at(order,i) = let
  val+ BidiOrder(output,total) = order
in bufn_get32(output,i) end
implement bidi_order_index(order,i) = bidi_order_at(order,bidi_order_ix(order,i))

fun shift{c,n,i:nat | 4*(i+n) <= c} .<n>. (n: int(n), output: !BufN(c), i: int(i), start: int): void =
  if n = 0 then () else let
    val () = bufn_set32(output,i,iadd(start,bufn_get32(output,i)))
  in shift(n-1,output,i+1,start) end

implement bidi_order_shift(order,start) = let
  val+ BidiOrder(output,total) = order
in shift(total,output,0,start) end
implement bidi_order_dispose(order) = let val+ ~BidiOrder(output,total) = order in bufn_free(output) end
