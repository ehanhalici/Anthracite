staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"

(* Nine word columns of n entries (the capacity of the paragraph): each holds
   4*n bytes, checked once when the runs are made, so every access below n is
   proven; the public accessors test their index against n first. *)
datavtype BidiRunsOf(n:int) = {a,b,c,d,e,f,g,h,i:nat | 4*n <= a; 4*n <= b; 4*n <= c; 4*n <= d; 4*n <= e;
    4*n <= f; 4*n <= g; 4*n <= h; 4*n <= i}
  BidiRuns(n) of (BufN(a), BufN(b), BufN(c), BufN(d), BufN(e), BufN(f), BufN(g), BufN(h), BufN(i), int(n))
vtypedef BidiRuns = [n:nat] BidiRunsOf(n)
typedef RunCounts = @{active=int, runs=int}
fun bidi_runs_make{n:nat}(capacity: int(n)): BidiRunsOf(n)
fun bidi_runs_dispose(runs: BidiRuns): void
fun bidi_runs_build(runs: !BidiRuns, work: !BidiWork): RunCounts
fun bidi_runs_link(runs: !BidiRuns, work: !BidiWork, counts: RunCounts, base: int): void
fun bidi_runs_sequence(runs: !BidiRuns, work: !BidiWork, root: int, capacity: int): BidiSequence
fun bidi_run_active{n:nat}(runs: !BidiRunsOf(n), i: int): int
fun bidi_run_set_active{n:nat}(runs: !BidiRunsOf(n), i: int, cp: int): void
fun bidi_run_map{n:nat}(runs: !BidiRunsOf(n), cp: int): int
fun bidi_run_set_map{n:nat}(runs: !BidiRunsOf(n), cp: int, run: int): void
fun bidi_run_start{n:nat}(runs: !BidiRunsOf(n), i: int): int
fun bidi_run_set_start{n:nat}(runs: !BidiRunsOf(n), i: int, start: int): void
fun bidi_run_end{n:nat}(runs: !BidiRunsOf(n), i: int): int
fun bidi_run_set_end{n:nat}(runs: !BidiRunsOf(n), i: int, endpos: int): void
fun bidi_run_next{n:nat}(runs: !BidiRunsOf(n), i: int): int
fun bidi_run_set_next{n:nat}(runs: !BidiRunsOf(n), i: int, next: int): void
fun bidi_run_incoming{n:nat}(runs: !BidiRunsOf(n), i: int): bool
fun bidi_run_set_incoming{n:nat}(runs: !BidiRunsOf(n), i: int): void
fun bidi_run_before{n:nat}(runs: !BidiRunsOf(n), i: int): int
fun bidi_run_set_before{n:nat}(runs: !BidiRunsOf(n), i: int, level: int): void
fun bidi_run_after{n:nat}(runs: !BidiRunsOf(n), i: int): int
fun bidi_run_set_after{n:nat}(runs: !BidiRunsOf(n), i: int, level: int): void
fun bidi_run_level{n:nat}(runs: !BidiRunsOf(n), i: int): int
fun bidi_run_set_level{n:nat}(runs: !BidiRunsOf(n), i: int, level: int): void
