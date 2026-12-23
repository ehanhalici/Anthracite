(* Test probes over a plan: an index outside the plan reads as ~1, which no fixture
   expects, so a miss shows up as a failed comparison instead of an abort. *)
staload "airlock.sats"

fun probe_lookup{kind:int}{n,m,f:nat}(p: !OtStagePlanAt(kind, n, m, f), index: int): int = let
    val i = airlock_int(index)
    val n = ot_plan_lookup_count(p)
in
    if i >= 0 then
        (if i < n then ot_plan_lookup(p, i) else ~1)
    else
        ~1
end

fun probe_count{kind:int}{n,m,f:nat}(p: !OtStagePlanAt(kind, n, m, f), index: int): int = let
    val i = airlock_int(index)
    val n = ot_plan_lookup_count(p)
in
    if i >= 0 then
        (if i < n then ot_plan_feature_count(p, i) else ~1)
    else
        ~1
end

fun probe_owner{kind:int}{n,m,f:nat}(
    p: !OtStagePlanAt(kind, n, m, f),
    index: int,
    at: int
): int = let
    val i = airlock_int(index)
    val n = ot_plan_lookup_count(p)
in
    if i >= 0 then (
        if i < n then let
            val @(start, count) = ot_plan_row(p, i)
            val j = airlock_int(at)
        in
            if j >= 0 then (
                if j < count then
                    ot_plan_owner(p, start, j)
                else
                    ~1
            ) else
                ~1
        end else
            ~1
    ) else
        ~1
end
