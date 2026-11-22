#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
#include "data_text/unicode/buf_slot.hats"
(* invariant: run chains are acyclic and no longer than the run count *)
fun sequence_exhausted(): int = anth_die_int()

fun sequence_size {r:nat}{n:nat} .<n>. (n: int(n), runs: !BidiRunsOf(r), run: int, total: int): int =
  if n = 0 then sequence_exhausted() else if ilt(run,0) then sequence_exhausted() else let
    val size = isub(bidi_run_end(runs,run),bidi_run_start(runs,run))
    val next = bidi_run_next(runs,run)
    val count = iadd(total,size)
  in if ilt(next,0) then count else sequence_size(n-1,runs,next,count) end

(* Slots offset..offset+n of the output are below t, and 4*t <= c: proven. *)
fun copy_run {r:nat}{c,o,n:nat | 4*(o+n) <= c} .<n>. (
  n: int(n), runs: !BidiRunsOf(r), output: !BufN(c), at: int, offset: int(o)
): void = if n = 0 then () else let
  val () = bufn_set32(output,offset,bidi_run_active(runs,at))
in copy_run(n-1,runs,output,iadd(at,1),offset+1) end

(* One check per run: its size must fit in the free tail of the output. *)
fun append_runs {r:nat}{c,t,f:nat | 4*t <= c; f <= t}{n:nat} .<n>. (
  n: int(n), runs: !BidiRunsOf(r), output: !BufN(c), run: int, filled: int(f), total: int(t)
): [g:nat | g <= t] @(int, int(g)) =
  if ilt(run,0) then let val _ = sequence_exhausted() in @(0,0) end
  else if n = 0 then let val _ = sequence_exhausted() in @(0,0) end else let
    val start = bidi_run_start(runs,run)
    val sz = airlock_nat(isub(bidi_run_end(runs,run),start))
  in if filled + sz <= total then let
      val () = copy_run(sz,runs,output,start,filled)
      val next = bidi_run_next(runs,run)
    in if ilt(next,0) then @(run,filled+sz) else append_runs(n-1,runs,output,next,filled+sz,total) end
    else let val _ = sequence_exhausted() in @(0,0) end end

implement bidi_runs_sequence(runs,work,root,capacity) = let
  val size = sequence_size(airlock_nat(iadd(capacity,1)),runs,root,0)
  val total = airlock_nat(size)
  val [c:int] indices = alloc(4*total)
  val @(last,count) = append_runs(airlock_nat(iadd(capacity,1)),runs,indices,root,0,total)
  val sos = bidi_level_direction(bidi_run_before(runs,root))
  val eos = bidi_level_direction(bidi_run_after(runs,last))
  val level = bidi_run_level(runs,root)
in BidiSequence(indices,count,sos,eos,level) end
