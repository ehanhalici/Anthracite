#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"

(* Run links point to strictly later runs (an isolate initiator links to the run of its matching
   PDI), so the chain walks end by run index: r - k. The runs of a chain are disjoint spans of the
   active scalars, so their scalars sum to at most r. The size is ~1 when a stored link does not
   lead to a later run, a run ends before its start, or the spans exceed r. *)
fun sequence_size{r:nat | r <= SZ_MAX}{k:nat | k < r}{t:nat | t <= r} .<r-k>. (
    runs: !BidiRunsOf(r),
    cap: int(r),
    run: int(k),
    total: int(t)
):<!wrt> [u:int | ~1 <= u; u <= r] int(u) = let
    val start = bidi_run_start(runs, run)
    val finish = bidi_run_end(runs, run)
    val next = bidi_run_next(runs, run)
in
    if finish < start then
        ~1
    else if finish - start > cap - total then
        ~1
    else let
        val count = total + (finish - start)
    in
        if next < 0 then
            count
        else if next > run then
            sequence_size(runs, cap, next, count)
        else
            ~1
    end
end

(* Slots offset..offset+m of the output are below t, and t <= c: proven. *)
fun copy_run{r:nat | r <= SZ_MAX}{c,o,m,p:nat | c <= SZ_MAX; o + m <= c; p + m <= r} .<m>. (
    m: int(m),
    runs: !BidiRunsOf(r),
    output: !arrayptr(Ix(r), c),
    at: int(p),
    offset: int(o)
):<1> void =
    if m = 0 then
        ()
    else let
        val () = arrayptr_set_at_gint<Ix(r)>(output, offset, bidi_run_active(runs, at))
    in
        copy_run(m - 1, runs, output, at + 1, offset + 1)
    end

(* The last run of the chain and the slots filled; last is ~1 when the chain broke. *)
typedef Appended(r:int,t:int) = [l:int | ~1 <= l; l < r][g:nat | g <= t] @{
    last = int(l),
    count = int(g)
}

(* One check per run: its scalars fit in the free tail of the output (the start and the end of a run are
   typed positions of the scalars, so they are below r already). *)
fun append_runs
    {r:nat | r <= SZ_MAX}
    {c,t,f:nat | c <= SZ_MAX; t <= c; f <= t}
    {k:nat | k < r}
    .<r-k>.
(
    runs: !BidiRunsOf(r),
    output: !arrayptr(Ix(r), c),
    run: int(k),
    filled: int(f),
    total: int(t)
):<1> Appended(r, t) = let
    val start = bidi_run_start(runs, run)
    val finish = bidi_run_end(runs, run)
in
    if finish < start then
        @{last = ~1, count = filled}
    else if finish - start > total - filled then
        @{last = ~1, count = filled}
    else let
        val () = copy_run(finish - start, runs, output, start, filled)
        val next = bidi_run_next(runs, run)
        val count = filled + (finish - start)
    in
        if next < 0 then
            @{last = run, count = count}
        else if next > run then
            append_runs(runs, output, next, count, total)
        else
            @{last = ~1, count = count}
    end
end

fn built{r:nat | r <= SZ_MAX}{c,t:nat | t <= c; c <= r}{i:nat | i < r}(
    runs: !BidiRunsOf(r),
    indices: arrayptr(Ix(r), c),
    root: int(i),
    total: int(t),
    size: int(c)
):<1> BidiSequenceBuilt(r) = let
    val done = append_runs(runs, indices, root, 0, total)
    val last = done.last
in
    if last < 0 then let
        val () = mem_array_free(indices, i2sz(size))
    in
        SequenceBroken()
    end else let
        val sos = bidi_level_direction(bidi_run_before(runs, root))
        val eos = bidi_level_direction(bidi_run_after(runs, last))
        val level = bidi_run_level(runs, root)
    in
        SequenceBuilt(BidiSequence(indices, size, done.count, sos, eos, level))
    end
end

(* The witness of the typed column is the first active scalar: root < r, so r > 0. *)
implement bidi_runs_sequence{n}{i}(runs, root) = let
    val cap = bidi_runs_capacity(runs)
    val total = sequence_size(runs, cap, root, 0)
in
    if total < 0 then
        SequenceBroken()
    else let
        val indices = mem_array_make_elt<Ix(n)>(i2sz(total), bidi_run_active(runs, 0))
    in
        built(runs, indices, root, total, total)
    end
end
