#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "data_text/bidi/bidi_column.hats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"

(* active starts as position 0 (the build writes each slot before it is read), the run of a scalar
   and the links as ~1, starts and ends as 0, the flags false and the levels 0: every entry is typed
   from birth. *)
implement bidi_runs_make{n}(capacity) = let
    val none: PosOf(n) = ~1
    val zero: CountOf(n) = 0
    val ground: BidiDepth = 0
    val size = i2sz(capacity)
in
    BidiRuns(
        bidi_ix_column(capacity),
        mem_array_make_elt<PosOf(n)>(size, none),
        mem_array_make_elt<CountOf(n)>(size, zero),
        mem_array_make_elt<CountOf(n)>(size, zero),
        mem_array_make_elt<PosOf(n)>(size, none),
        mem_array_make_elt<bool>(size, false),
        mem_array_make_elt<BidiDepth>(size, ground),
        mem_array_make_elt<BidiDepth>(size, ground),
        mem_array_make_elt<BidiDepth>(size, ground),
        capacity
    )
end

implement bidi_runs_dispose(runs) = let
    val+ ~BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
    val size = i2sz(n)
    val () = mem_array_free(active, size)
    val () = mem_array_free(mapping, size)
    val () = mem_array_free(starts, size)
    val () = mem_array_free(ends, size)
    val () = mem_array_free(links, size)
    val () = mem_array_free(incoming, size)
    val () = mem_array_free(before, size)
    val () = mem_array_free(after, size)
in
    mem_array_free(levels, size)
end

implement bidi_runs_capacity(runs) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    n
end

implement bidi_run_active{n}{i}(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
in
    arrayptr_get_at_gint<Ix(n)>(active, i)
end

implement bidi_run_set_active{n}{i,c}(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
    val v: Ix(n) = value
in
    arrayptr_set_at_gint<Ix(n)>(active, i, v)
end

implement bidi_run_map{n}{i}(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
in
    arrayptr_get_at_gint<PosOf(n)>(mapping, i)
end

implement bidi_run_set_map{n}{i}{c}(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
    val v: PosOf(n) = value
in
    arrayptr_set_at_gint<PosOf(n)>(mapping, i, v)
end

implement bidi_run_start{n}{i}(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
in
    arrayptr_get_at_gint<CountOf(n)>(starts, i)
end

implement bidi_run_set_start{n}{i,s}(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
    val v: CountOf(n) = value
in
    arrayptr_set_at_gint<CountOf(n)>(starts, i, v)
end

implement bidi_run_end{n}{i}(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
in
    arrayptr_get_at_gint<CountOf(n)>(ends, i)
end

implement bidi_run_set_end{n}{i,e}(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
    val v: CountOf(n) = value
in
    arrayptr_set_at_gint<CountOf(n)>(ends, i, v)
end

implement bidi_run_next{n}{i}(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
in
    arrayptr_get_at_gint<PosOf(n)>(links, i)
end

implement bidi_run_set_next{n}{i}{c}(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, cnt) = runs
    val v: PosOf(n) = value
in
    arrayptr_set_at_gint<PosOf(n)>(links, i, v)
end

implement bidi_run_before(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    arrayptr_get_at_gint<BidiDepth>(before, i)
end

implement bidi_run_set_before(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    arrayptr_set_at_gint<BidiDepth>(before, i, value)
end

implement bidi_run_after(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    arrayptr_get_at_gint<BidiDepth>(after, i)
end

implement bidi_run_set_after(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    arrayptr_set_at_gint<BidiDepth>(after, i, value)
end

implement bidi_run_level(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    arrayptr_get_at_gint<BidiDepth>(levels, i)
end

implement bidi_run_set_level(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    arrayptr_set_at_gint<BidiDepth>(levels, i, value)
end

implement bidi_run_incoming(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    arrayptr_get_at_gint<bool>(incoming, i)
end

implement bidi_run_set_incoming(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    arrayptr_set_at_gint<bool>(incoming, i, true)
end
