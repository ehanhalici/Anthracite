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

(* k runs over a active scalars at scalar i: k <= a <= i < n, so run k and
   active slot a are free slots below n. *)
fn new_run{n,k,a:nat | k < n; a <= n; n <= SZ_MAX}(
    runs: !BidiRunsOf(n),
    count: int(k),
    at: int(a),
    level: BidiDepth
):<!wrt> void = let
    val () = bidi_run_set_start(runs, count, at)
    val () = bidi_run_set_next(runs, count, ~1)
in
    bidi_run_set_level(runs, count, level)
end

(* The run count after scalar i joins the last run or opens a new one. *)
fn open_run{n,k,a:nat | k < n; a <= n; n <= SZ_MAX}(
    runs: !BidiRunsOf(n),
    count: int(k),
    at: int(a),
    level: BidiDepth
):<!wrt> [t:int | 1 <= t; k <= t; t <= k + 1] int(t) =
    if count = 0 then let
        val () = new_run(runs, count, at, level)
    in
        1
    end else if bidi_run_level(runs, count - 1) != level then let
        val () = new_run(runs, count, at, level)
    in
        count + 1
    end else
        count

fn add_active{n,i:nat | i < n; n <= SZ_MAX}{a,k:nat | k <= a; a <= i}(
    runs: !BidiRunsOf(n),
    work: !BidiExplicitOf(n),
    cp: int(i),
    active: int(a),
    count: int(k)
):<!wrt> [b,t:nat | t <= b; b <= i + 1] @{active = int(b), runs = int(t)} = let
    val total = open_run(runs, count, active, bidi_level_at(work, cp))
    val () = bidi_run_set_active(runs, active, cp)
    val () = bidi_run_set_map(runs, cp, total - 1)
    val () = bidi_run_set_end(runs, total - 1, active + 1)
in
    @{active = active + 1, runs = total}
end

fun build{n:nat | n <= SZ_MAX}{m,i:nat | i + m <= n}{a,k:nat | k <= a; a <= i} .<m>. (
    m: int(m),
    runs: !BidiRunsOf(n),
    work: !BidiExplicitOf(n),
    cp: int(i),
    active: int(a),
    count: int(k)
):<!wrt> [b,t:nat | t <= b; b <= n] @{active = int(b), runs = int(t)} =
    if m = 0 then
        @{active = active, runs = count}
    else let
        val () = bidi_run_set_map(runs, cp, ~1)
    in
        if bidi_class_is_removed(bidi_original_at(work, cp)) then
            build(m - 1, runs, work, cp + 1, active, count)
        else let
            val next = add_active(runs, work, cp, active, count)
        in
            build(m - 1, runs, work, cp + 1, next.active, next.runs)
        end
    end

implement bidi_runs_build(runs, work) = let
    val n = bidi_count(work)
in
    build(n, runs, work, 0, 0, 0)
end
