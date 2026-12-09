#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "foundation/instant.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/application/work_rate.sats"

(* The time budget of each job in one pass, in 1/16 microseconds: 6 ms of wrap lines, 4 ms of
   embed grants (the budgets the clock enforced before the core lost it). *)
macdef LINE_BUDGET = 96000
macdef EMBED_BUDGET = 64000
(* The most a pass may be given: a deferred document is shaped in 64-line steps at first; a
   cheap line never asks for more than this; a cheap embed not more than 64 grants. *)
macdef LINE_QUOTA_MAX = 4096
macdef EMBED_QUOTA_MAX = 64

(* A natural quotient by a positive divisor is natural and at most the dividend (prelude DIVMOD lemmas). *)
prfn quotient_le{x,y:int | x >= 0; y >= 1}(): [0 <= ndiv(x,y); ndiv(x,y) <= x] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval [e:int] pe = mul_istot{q,y - 1}()
    prval () = mul_nat_nat_nat(pe)
    prval p1 = mul_make{q,1}()
    prval pall = mul_distribute(pe, p1)
    prval () = mul_isfun(pall, pq)
in
end

(* Microseconds from start to stop: 0 when stop is not after start, 2 s at most. *)
fun elapsed_us(start: Tick, stop: Tick): ElapsedUs = let
    val ds = stop.seconds - start.seconds
in
    if ds < 0 then
        0
    else if ds > 1 then
        2000000
    else let
        val ns = ds * 1000000000 + stop.nanos - start.nanos
    in
        if ns <= 0 then 0 else ns / 1000
    end
end

(* 3/4 of the old estimate and 1/4 of the new reading. *)
fun smooth_us(old: ElapsedUs, now: ElapsedUs): ElapsedUs = (old * 3 + now) / 4

fun smooth_cost(old: WorkCost, now: WorkCost): WorkCost = (old * 3 + now) / 4

(* The cost of one of `units` units that took `us` beyond the drawing's base_us. *)
fun unit_cost{e,b:nat | e <= ELAPSED_US_MAX; b <= ELAPSED_US_MAX}{u:pos | u <= WORK_QUOTA_MAX}(
    us: int(e),
    base: int(b),
    units: int(u)
): WorkCost =
    if us > base then let
        prval () = quotient_le{(e - b) * 16,u}()
    in
        ((us - base) * 16) / units
    end else
        0

(* A budget over a unit's cost, between 1 and the job's most. *)
fun quota_of{b,m:pos | m <= WORK_QUOTA_MAX}{c:nat | c <= WORK_COST_MAX}(
    budget: int(b),
    cost: int(c),
    most: int(m)
): WorkUnits =
    if cost < 1 then
        most
    else let
        prval () = quotient_le{b,c}()
        val q = budget / cost
    in
        if q > most then most else if q < 1 then 1 else q
    end

(* The units of a pass's quota it used. *)
fun used_units(given: WorkUnits, left: WorkUnits): WorkUnits =
    if left <= given then given - left else 0

(* The cost at which a budget buys `share` units (no cost for an empty share: its job then
   gets its most until a pass measures it). *)
fun start_cost{b:pos | b <= WORK_COST_MAX}{s:nat}(budget: int(b), share: int(s)): WorkCost =
    if share > 0 then let
        prval () = quotient_le{b,s}()
    in
        budget / share
    end else
        0

implement work_rate_start() = let
    val share = cache_work_quota_default()
in
    @{
        base_us = 0,
        line_cost = start_cost(LINE_BUDGET, share.lines),
        embed_cost = start_cost(EMBED_BUDGET, share.embeds)
    }
end

implement work_rate_quota(rate) =
    @{
        embeds = quota_of(EMBED_BUDGET, rate.embed_cost, EMBED_QUOTA_MAX),
        lines = quota_of(LINE_BUDGET, rate.line_cost, LINE_QUOTA_MAX)
    }

implement work_rate_learn(rate, given, left, start, stop) = let
    val us = elapsed_us(start, stop)
    val lines = used_units(given.lines, left.lines)
    val embeds = used_units(given.embeds, left.embeds)
in
    if lines = 0 then (
        if embeds = 0 then
            @{
                base_us = smooth_us(rate.base_us, us),
                line_cost = rate.line_cost,
                embed_cost = rate.embed_cost
            }
        else
            @{
                base_us = rate.base_us,
                line_cost = rate.line_cost,
                embed_cost = smooth_cost(rate.embed_cost, unit_cost(us, rate.base_us, embeds))
            }
    ) else if embeds = 0 then
        @{
            base_us = rate.base_us,
            line_cost = smooth_cost(rate.line_cost, unit_cost(us, rate.base_us, lines)),
            embed_cost = rate.embed_cost
        }
    else
        rate
end
