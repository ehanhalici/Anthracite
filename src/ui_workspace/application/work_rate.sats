(* The shell's measure of the frame's background work. The core does a quota of it per draw
   pass (ui_render.sats, WorkQuota) and reads no clock; the shell times each pass, learns what
   one unit of each job costs, and sizes the next pass's quota so that the work fits its time
   budget (wrap lines 6 ms, embed grants 4 ms per pass, as the clock budgets did before).

   A pass's time is the drawing plus the background work in it. The drawing alone is learned
   from passes that did no background work (base_us); a pass in which one job worked charges
   its time above that base to the units of that job. A pass in which both worked teaches
   neither (the share of each is unknown). Every estimate is a smoothed integer (3/4 old,
   1/4 new); nothing is allocated. *)
staload "foundation/instant.sats"
staload "ui_workspace/render/ui_render.sats"

(* Microseconds of one pass, capped at 2 s (a longer pass teaches the same as a 2 s one). *)
stadef ELAPSED_US_MAX = 2000000
typedef ElapsedUs = [e:nat | e <= ELAPSED_US_MAX] int(e)
(* The cost of one unit in 1/16 microseconds. *)
stadef WORK_COST_MAX = 32000000
typedef WorkCost = [c:nat | c <= WORK_COST_MAX] int(c)

typedef WorkRate = @{
    base_us = ElapsedUs,
    line_cost = WorkCost,
    embed_cost = WorkCost
}

(* Before any measurement: the costs at which a pass's quota is the core's default share. *)
fun work_rate_start(): WorkRate
(* The quota of the next pass: each job's budget over the cost of its unit, at least 1. *)
fun work_rate_quota(rate: WorkRate): WorkQuota
(* A pass given `given` left `left` (cache_work_left) after running from `start` to `stop`. *)
fun work_rate_learn(
    rate: WorkRate,
    given: WorkQuota,
    left: WorkQuota,
    start: Tick,
    stop: Tick
): WorkRate
