#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"

(* Run links point to strictly later runs (an isolate initiator links to the
   run of its matching PDI), so the chain walks end by run index: r - k. A
   stored link that does not lead to a later run ends the walk with ok = false. *)
typedef Sized = [t:nat] @{
    ok = bool,
    total = int(t)
}

fun sequence_size{r:nat}{k:nat | k < r}{t:nat} .<r-k>. (
    runs: !BidiRunsOf(r),
    run: int(k),
    total: int(t)
): Sized = let
    val span = bidi_run_end(runs, run) - bidi_run_start(runs, run)
    val next = bidi_run_next(runs, run)
in
    if span < 0 then
        @{ok = false, total = total}
    else let
        val count = total + span
    in
        if next < 0 then
            @{ok = true, total = count}
        else if next > run then
            sequence_size(runs, next, count)
        else
            @{ok = false, total = count}
    end
end

(* Slots offset..offset+m of the output are below t, and t <= c: proven. *)
fun copy_run{r:nat}{c,o,m,p:nat | o + m <= c; p + m <= r} .<m>. (
    m: int(m),
    runs: !BidiRunsOf(r),
    output: !arrayptr(Ix(r), c),
    at: int(p),
    offset: int(o)
): void =
    if m = 0 then
        ()
    else let
        val () = arrayptr_set_at_gint<Ix(r)>(output, offset, bidi_run_active(runs, at))
    in
        copy_run(m - 1, runs, output, at + 1, offset + 1)
    end

typedef Appended(r:int,t:int) = [l,g:nat | l < r; g <= t] @{
    ok = bool,
    last = int(l),
    count = int(g)
}

(* One check per run: its scalars fit in the free tail of the output (the start and the end of a run are
   typed positions of the scalars, so they are below r already). *)
fun append_runs{r:nat}{c,t,f:nat | t <= c; f <= t}{k:nat | k < r} .<r-k>. (
    runs: !BidiRunsOf(r),
    output: !arrayptr(Ix(r), c),
    run: int(k),
    filled: int(f),
    total: int(t)
): Appended(r, t) = let
    val start = bidi_run_start(runs, run)
    val finish = bidi_run_end(runs, run)
in
    if finish < start then
        @{ok = false, last = run, count = filled}
    else if filled + (finish - start) > total then
        @{ok = false, last = run, count = filled}
    else let
        val () = copy_run(finish - start, runs, output, start, filled)
        val next = bidi_run_next(runs, run)
    in
        if next < 0 then
            @{ok = true, last = run, count = filled + (finish - start)}
        else if next > run then
            append_runs(runs, output, next, filled + (finish - start), total)
        else
            @{ok = false, last = run, count = filled + (finish - start)}
    end
end

fun built{r:nat}{c,t:nat | t <= c}{i:nat | i < r}(
    runs: !BidiRunsOf(r),
    indices: arrayptr(Ix(r), c),
    root: int(i),
    total: int(t),
    size: int(c)
): BidiSequenceBuilt(r) = let
    val done = append_runs(runs, indices, root, 0, total)
in
    if not(done.ok) then let
        val () = mem_array_free(indices, i2sz(size))
    in
        SequenceBroken()
    end else let
        val sos = bidi_level_direction(bidi_run_before(runs, root))
        val eos = bidi_level_direction(bidi_run_after(runs, done.last))
        val level = bidi_run_level(runs, root)
    in
        SequenceBuilt(BidiSequence(indices, size, done.count, sos, eos, level))
    end
end

(* The witness of the typed column is the first active scalar: root < r, so r > 0. *)
implement bidi_runs_sequence{n}{i}(runs, root) = let
    val size = sequence_size(runs, root, 0)
in
    if not(size.ok) then
        SequenceBroken()
    else let
        val total = size.total
        val indices = mem_array_make_elt<Ix(n)>(i2sz(total), bidi_run_active(runs, 0))
    in
        built(runs, indices, root, total, total)
    end
end
