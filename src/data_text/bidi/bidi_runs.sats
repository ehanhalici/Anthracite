staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"

(* Nine word columns of n entries (the capacity of the paragraph): each holds
   4*n bytes, checked once when the runs are made, so every access below n is
   proven; the accessors take positions proven below n, and a stored
   position passes bidi_run_ix first. *)
datavtype BidiRunsOf(n:int) = {a,b,c,d,e,f,g,h,i:nat | 4*n <= a; 4*n <= b; 4*n <= c; 4*n <= d; 4*n <= e;
    4*n <= f; 4*n <= g; 4*n <= h; 4*n <= i}
  BidiRuns(n) of (BufN(a), BufN(b), BufN(c), BufN(d), BufN(e), BufN(f), BufN(g), BufN(h), BufN(i), int(n))
vtypedef BidiRuns = [n:nat] BidiRunsOf(n)
(* Counts after the build pass over n scalars: r runs over a active scalars. *)
typedef RunCountsOf(n:int) = [a,r:nat | r <= a; a <= n] @{active=int(a), runs=int(r)}
fun bidi_runs_make{n:nat}(capacity: int(n)): BidiRunsOf(n)
fun bidi_runs_dispose(runs: BidiRuns): void
fun bidi_runs_capacity{n:nat}(runs: !BidiRunsOf(n)): int(n)
fun bidi_runs_build{n:nat}(runs: !BidiRunsOf(n), work: !BidiWorkOf(n)): RunCountsOf(n)
fun bidi_runs_link{n:nat}(runs: !BidiRunsOf(n), work: !BidiWorkOf(n), counts: RunCountsOf(n), base: int): void
(* The isolating run sequence rooted at run i, following the stored links. *)
datavtype BidiSequenceBuilt = {s:nat} SequenceBuilt of BidiSequenceOf(s) | SequenceBroken of ()
(* SequenceBroken when a stored link does not lead to a later run. *)
fun bidi_runs_sequence{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), root: int(i)): BidiSequenceBuilt
(* A run or scalar position read from a stored column, parsed once: the only
   run-time check of this owner. *)
fun bidi_run_ix{n:nat}(runs: !BidiRunsOf(n), i: int): Ix(n)
fun bidi_run_active{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): int
fun bidi_run_set_active{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i), cp: int): void
fun bidi_run_map{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): int
fun bidi_run_set_map{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i), run: int): void
fun bidi_run_start{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): int
fun bidi_run_set_start{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i), start: int): void
fun bidi_run_end{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): int
fun bidi_run_set_end{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i), endpos: int): void
fun bidi_run_next{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): int
fun bidi_run_set_next{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i), next: int): void
fun bidi_run_incoming{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): bool
fun bidi_run_set_incoming{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): void
fun bidi_run_before{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): int
fun bidi_run_set_before{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i), level: int): void
fun bidi_run_after{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): int
fun bidi_run_set_after{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i), level: int): void
fun bidi_run_level{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)): int
fun bidi_run_set_level{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i), level: int): void
