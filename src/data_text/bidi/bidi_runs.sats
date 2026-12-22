staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"

(* Nine columns of n entries (the capacity of the paragraph), each typed: active holds positions below
   n, the run of a scalar and the links hold a run below n or ~1, starts and ends hold 0..n, the
   incoming flags are bools and the before / after / run levels are explicit levels (BidiDepth). Each value is
   proven where it is written, so every read is already a value of its range. n is the size of a
   work, so a size too (n <= SZ_MAX). *)
typedef CountOf(n:int) = [k:int | 0 <= k; k <= n] int(k)

datavtype BidiRunsOf(n:int) =
    {n <= SZ_MAX} BidiRuns(n) of (
        arrayptr(Ix(n), n),
        arrayptr(PosOf(n), n),
        arrayptr(CountOf(n), n),
        arrayptr(CountOf(n), n),
        arrayptr(PosOf(n), n),
        arrayptr(bool, n),
        arrayptr(BidiDepth, n),
        arrayptr(BidiDepth, n),
        arrayptr(BidiDepth, n),
        int(n)
    )

vtypedef BidiRuns = [n:nat] BidiRunsOf(n)

(* Counts after the build pass over n scalars: r runs over a active scalars. *)
typedef RunCountsOf(n:int) = [a,r:nat | r <= a; a <= n] @{
    active = int(a),
    runs = int(r)
}

fun bidi_runs_make{n:nat | n <= SZ_MAX}(capacity: int(n)):<1> BidiRunsOf(n)
fun bidi_runs_dispose(runs: BidiRuns):<1> void
fn bidi_runs_capacity{n:nat}(runs: !BidiRunsOf(n)):<1> [n <= SZ_MAX] int(n)
fun bidi_runs_build{n:nat}(runs: !BidiRunsOf(n), work: !BidiExplicitOf(n)):<1> RunCountsOf(n)
(* false when the stored columns break an invariant of the build pass (an empty run, an isolate whose
   matching PDI is in no run); the caller reports the paragraph as rejected. *)
fun bidi_runs_link{n:nat}(
    runs: !BidiRunsOf(n),
    work: !BidiExplicitOf(n),
    counts: RunCountsOf(n),
    base: BidiBase
):<1> bool

(* The isolating run sequence rooted at run i, following the stored links. *)
datavtype BidiSequenceBuilt(w:int) =
      {s:nat} SequenceBuilt of BidiSequenceOf(s, w)
    | SequenceBroken of ()

(* SequenceBroken when a stored link does not lead to a later run. *)
fun bidi_runs_sequence{n:nat}{i:nat | i < n}(
    runs: !BidiRunsOf(n),
    root: int(i)
):<1> BidiSequenceBuilt(n)
fun bidi_run_active{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<1> Ix(n)
fun bidi_run_set_active{n:nat}{i,c:nat | i < n; c < n}(
    runs: !BidiRunsOf(n),
    i: int(i),
    cp: int(c)
):<!wrt> void
fun bidi_run_map{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> PosOf(n)
fun bidi_run_set_map{n:nat}{i:nat | i < n}{c:int | ~1 <= c; c < n}(
    runs: !BidiRunsOf(n),
    i: int(i),
    run: int(c)
):<!wrt> void
fun bidi_run_start{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> CountOf(n)
fun bidi_run_set_start{n:nat}{i,s:nat | i < n; s <= n}(
    runs: !BidiRunsOf(n),
    i: int(i),
    start: int(s)
):<!wrt> void
fun bidi_run_end{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> CountOf(n)
fun bidi_run_set_end{n:nat}{i,e:nat | i < n; e <= n}(
    runs: !BidiRunsOf(n),
    i: int(i),
    endpos: int(e)
):<!wrt> void
fun bidi_run_next{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> PosOf(n)
fun bidi_run_set_next{n:nat}{i:nat | i < n}{c:int | ~1 <= c; c < n}(
    runs: !BidiRunsOf(n),
    i: int(i),
    next: int(c)
):<!wrt> void
fun bidi_run_incoming{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> bool
fun bidi_run_set_incoming{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> void
fun bidi_run_before{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> BidiDepth
fun bidi_run_set_before{n:nat}{i:nat | i < n}(
    runs: !BidiRunsOf(n),
    i: int(i),
    level: BidiDepth
):<!wrt> void
fun bidi_run_after{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> BidiDepth
fun bidi_run_set_after{n:nat}{i:nat | i < n}(
    runs: !BidiRunsOf(n),
    i: int(i),
    level: BidiDepth
):<!wrt> void
fun bidi_run_level{n:nat}{i:nat | i < n}(runs: !BidiRunsOf(n), i: int(i)):<!wrt> BidiDepth
fun bidi_run_set_level{n:nat}{i:nat | i < n}(
    runs: !BidiRunsOf(n),
    i: int(i),
    level: BidiDepth
):<!wrt> void
