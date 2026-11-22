#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"
#include "data_text/unicode/buf_slot.hats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"

(* Run links point to strictly later runs (an isolate initiator links to the
   run of its matching PDI), so the chain walks end by run index: r - k. A
   stored link that does not lead to a later run ends the walk with ok = false. *)
typedef Sized = @{ok=bool,total=int}
fun sequence_size {r:nat}{k:nat | k < r} .<r-k>. (runs: !BidiRunsOf(r), run: int(k), total: int): Sized = let
  val span = isub(bidi_run_end(runs,run),bidi_run_start(runs,run))
  val count = iadd(total,span)
  val next = bidi_run_next(runs,run)
in if ilt(span,0) then @{ok=false,total=count}
  else if ilt(next,0) then @{ok=true,total=count} else let
    val j = bidi_run_ix(runs,next)
  in if j > run then sequence_size(runs,j,count) else @{ok=false,total=count} end end

(* Slots offset..offset+m of the output are below t, and 4*t <= c: proven. *)
fun copy_run {r:nat}{c,o,m,p:nat | 4*(o+m) <= c; p+m <= r} .<m>. (
  m: int(m), runs: !BidiRunsOf(r), output: !BufN(c), at: int(p), offset: int(o)
): void = if m = 0 then () else let
  val () = bufn_set32(output,offset,bidi_run_active(runs,at))
in copy_run(m-1,runs,output,at+1,offset+1) end

typedef Appended(r:int,t:int) = [l,g:nat | l < r; g <= t] @{ok=bool,last=int(l),count=int(g)}

(* One check per run: its scalars lie below r and fit in the free tail of the output. *)
fun append_runs {r:nat}{c,t,f:nat | 4*t <= c; f <= t}{k:nat | k < r} .<r-k>. (
  runs: !BidiRunsOf(r), cap: int(r), output: !BufN(c), run: int(k), filled: int(f), total: int(t)
): Appended(r,t) = let
  val start = airlock_int(bidi_run_start(runs,run))
  val finish = airlock_int(bidi_run_end(runs,run))
in if start < 0 then @{ok=false,last=run,count=filled}
  else if finish < start then @{ok=false,last=run,count=filled}
  else if finish > cap then @{ok=false,last=run,count=filled}
  else if filled + (finish - start) > total then @{ok=false,last=run,count=filled}
  else let
    val () = copy_run(finish-start,runs,output,start,filled)
    val next = bidi_run_next(runs,run)
  in if ilt(next,0) then @{ok=true,last=run,count=filled+(finish-start)} else let
      val j = bidi_run_ix(runs,next)
    in if j > run then append_runs(runs,cap,output,j,filled+(finish-start),total)
      else @{ok=false,last=run,count=filled+(finish-start)} end end end

fun built {r:nat}{c,t:nat | 4*t <= c}{i:nat | i < r}(
  runs: !BidiRunsOf(r), indices: BufN(c), root: int(i), total: int(t)): BidiSequenceBuilt = let
  val done = append_runs(runs,bidi_runs_capacity(runs),indices,root,0,total)
in if not(done.ok) then let val () = bufn_free(indices) in SequenceBroken() end else let
    val sos = bidi_level_direction(bidi_run_before(runs,root))
    val eos = bidi_level_direction(bidi_run_after(runs,done.last))
    val level = bidi_run_level(runs,root)
  in SequenceBuilt(BidiSequence(indices,done.count,sos,eos,level)) end end

implement bidi_runs_sequence(runs,root) = let
  val size = sequence_size(runs,root,0)
in if not(size.ok) then SequenceBroken() else let
    val total = airlock_nat(size.total)
    val [c:int] indices = alloc(4*total)
  in built(runs,indices,root,total) end end
