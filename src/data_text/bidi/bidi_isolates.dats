#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
#include "data_text/unicode/buf_slot.hats"

(* d open isolates are on the stack at scalar i, so d <= i: every push is a free slot. *)
fun match_one {w,c:nat | 4*w <= c}{i:nat | i < w}{d:nat | d <= i}(
  work: !BidiWorkOf(w), stack: !BufN(c), depth: int(d), i: int(i)
): [e:nat | e <= i+1] int(e) = let
  val kind = bidi_original_at(work,i)
in if bidi_class_is_isolate(kind) then let val () = bufn_set32(stack,depth,i) in depth+1 end
  else if not(bidi_class_is_pdi(kind)) then depth
  else if depth = 0 then depth else let
    val opening = bufn_get32(stack,depth-1)
    val () = bidi_set_match_at(work,bidi_work_ix(work,opening),i)
  in depth-1 end end

fun match_all {w,c:nat | 4*w <= c}{m,i:nat | i+m <= w}{d:nat | d <= i} .<m>. (
  m: int(m), work: !BidiWorkOf(w), stack: !BufN(c), depth: int(d), i: int(i)
): void = if m = 0 then () else let
  val next = match_one(work,stack,depth,i)
in match_all(m-1,work,stack,next,i+1) end

implement bidi_match_isolates(work) = let
  val n = bidi_count(work)
  val stack = alloc(4*n)
  val () = match_all(n,work,stack,0,0)
in bufn_free(stack) end
