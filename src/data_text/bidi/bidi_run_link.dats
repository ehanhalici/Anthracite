#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"

(* Level of the active scalar at position at, or base outside the active range (at is a run start
   minus one or a run end, so ~1 <= at <= n). *)
fn adjacent_level{n,a:nat | a <= n}{p:int | ~1 <= p; p <= n}(
    runs: !BidiRunsOf(n),
    work: !BidiExplicitOf(n),
    at: int(p),
    active: int(a),
    base: BidiBase
):<1> BidiDepth =
    if at < 0 then
        base
    else if at >= active then
        base
    else
        bidi_level_at(work, bidi_run_active(runs, at))

fn higher(a: BidiDepth, b: BidiDepth):<> BidiDepth = if a > b then a else b

(* Run i spans start..finish of the active scalars; cp is its last scalar,
   the one position read from stored data here. *)
fn save_boundaries{n,a,i:nat | a <= n; i < n}(
    runs: !BidiRunsOf(n),
    work: !BidiExplicitOf(n),
    i: int(i),
    cp: Ix(n),
    active: int(a),
    base: BidiBase
):<1> void = let
    val start = bidi_run_start(runs, i)
    val finish = bidi_run_end(runs, i)
    val level = bidi_run_level(runs, i)
    val before = adjacent_level(runs, work, start - 1, active, base)
    val after =
        if bidi_class_is_isolate(bidi_original_at(work, cp)) then
            base
        else
            adjacent_level(runs, work, finish, active, base)
    val () = bidi_run_set_before(runs, i, higher(level, before))
in
    bidi_run_set_after(runs, i, higher(level, after))
end

(* The matching PDI of an isolate initiator is a scalar of some run: false when it is in none. *)
fn link_isolate{n,i:nat | i < n}(
    runs: !BidiRunsOf(n),
    work: !BidiExplicitOf(n),
    run: int(i),
    cp: Ix(n)
):<!wrt> bool = let
    val matching = bidi_match_at(work, cp)
in
    if not(bidi_class_is_isolate(bidi_original_at(work, cp))) then
        true
    else if matching < 0 then
        true
    else let
        val next = bidi_run_map(runs, matching)
    in
        if next < 0 then
            false
        else if next = run then
            true
        else let
            val () = bidi_run_set_next(runs, run, next)
            val () = bidi_run_set_incoming(runs, next)
        in
            true
        end
    end
end

(* The last scalar of a run is read from its stored end; an empty run (end 0) breaks the build invariant. *)
fn link_run{n,a,i:nat | a <= n; i < n}(
    runs: !BidiRunsOf(n),
    work: !BidiExplicitOf(n),
    i: int(i),
    active: int(a),
    base: BidiBase
):<1> bool = let
    val finish = bidi_run_end(runs, i)
in
    if finish < 1 then
        false
    else let
        val cp = bidi_run_active(runs, finish - 1)
        val () = save_boundaries(runs, work, i, cp, active, base)
    in
        link_isolate(runs, work, i, cp)
    end
end

fun link_all{n,a:nat | a <= n; n <= SZ_MAX}{m,i:nat | i + m <= n} .<m>. (
    m: int(m),
    runs: !BidiRunsOf(n),
    work: !BidiExplicitOf(n),
    i: int(i),
    active: int(a),
    base: BidiBase
):<1> bool =
    if m = 0 then
        true
    else if link_run(runs, work, i, active, base) then
        link_all(m - 1, runs, work, i + 1, active, base)
    else
        false

implement bidi_runs_link(runs, work, counts, base) = let
    val n = bidi_count(work)
in
    link_all(counts.runs, runs, work, 0, counts.active, base)
end
