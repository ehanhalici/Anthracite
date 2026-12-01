#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
#include "foundation/checked_ix.hats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"
#include "data_text/private/buf_slot.hats"

(* active starts as the identity (a position below n each), the run of a scalar
   and the links as ~1, starts and ends as 0: every entry is typed from birth. *)
implement bidi_runs_make{n}(capacity) = let
    val size = 4 * capacity
    val none: PosOf(n) = ~1
    val zero: CountOf(n) = 0
in
    BidiRuns(
        mem_array_make_range(capacity),
        mem_array_make_elt<PosOf(n)>(i2sz(capacity), none),
        mem_array_make_elt<CountOf(n)>(i2sz(capacity), zero),
        mem_array_make_elt<CountOf(n)>(i2sz(capacity), zero),
        mem_array_make_elt<PosOf(n)>(i2sz(capacity), none),
        alloc(size),
        alloc(size),
        alloc(size),
        alloc(size),
        capacity
    )
end

implement bidi_runs_dispose(runs) = let
    val+ ~BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
    val () = mem_array_free(active, i2sz(n))
    val () = mem_array_free(mapping, i2sz(n))
    val () = mem_array_free(starts, i2sz(n))
    val () = mem_array_free(ends, i2sz(n))
    val () = mem_array_free(links, i2sz(n))
    val () = bufn_free(incoming)
    val () = bufn_free(before)
    val () = bufn_free(after)
in
    bufn_free(levels)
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
    checked_upto("bidi_run_before", bufn_get32(before, i), 255)
end

implement bidi_run_set_before(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    bufn_set32(before, i, value)
end

implement bidi_run_after(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    checked_upto("bidi_run_after", bufn_get32(after, i), 255)
end

implement bidi_run_set_after(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    bufn_set32(after, i, value)
end

implement bidi_run_level(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    checked_upto("bidi_run_level", bufn_get32(levels, i), 255)
end

implement bidi_run_set_level(runs, i, value) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    bufn_set32(levels, i, value)
end

implement bidi_run_incoming(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    igt(bufn_get32(incoming, i), 0)
end

implement bidi_run_set_incoming(runs, i) = let
    val+ BidiRuns(active, mapping, starts, ends, links, incoming, before, after, levels, n) = runs
in
    bufn_set32(incoming, i, 1)
end
