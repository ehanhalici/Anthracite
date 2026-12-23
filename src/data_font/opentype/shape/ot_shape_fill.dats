#include "data_font/opentype/shape/ot_shape_internal.hats"

(* The slots start .. start+n of the schedule are indexed: their sum is a size, so every index
   below adds without a check; a slot outside the schedule is not written. *)
fun rows{kind:int}{nb,im,f:nat | im <= nb}{n,m,i,r,q,s:nat | i + r == n; s + n <= SZ_MAX} .<r>. (
    left: int(r),
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, im, f),
    p: !OtStagePlanAt(kind, n, m, f),
    c: &OtShapeContext(kind, im, f),
    sc: !OtShapeSchedule(kind, q),
    stage: OtShapeStage,
    index: int(i),
    start: int(s)
):<1> bool =
    if left = 0 then
        true
    else let
        val row: OtShapeLookup = @{
            lookup = ot_plan_lookup(p, index),
            stage = stage,
            selection = ot_shape_plan_selection{kind}{n,m,i}{nb,im,f}(b, t, p, c, index)
        }
    in
        if ot_shape_schedule_set(sc, start + index, row) then
            rows{kind}{nb,im,f}(left - 1, b, t, p, c, sc, stage, index + 1, start)
        else
            false
    end

fn refused{kind:int}{m,f:nat}(t: !OtLayoutTableAt(kind, m, f)):<> Option_vt(OtError) = let
    val info = ot_layout_table_info(t)
in
    Some_vt(ot_error(OtCapacity(), info.span))
end

(* One stage's rows go to the schedule from the running start; a plan that is over budget, whose
   rows do not stay a size or do not fit the schedule is a capacity rejection. *)
fun walk{kind:int}{nb,m,f:nat | m <= nb}{n,q,i,s:nat | s <= SZ_MAX; i + n <= 9} .<n>. (
    left: int(n),
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    c: &OtShapeContext(kind, m, f),
    sc: !OtShapeSchedule(kind, q),
    index: int(i),
    start: int(s),
    remaining: &OtShapeBudget >> OtShapeBudget
):<1> Option_vt(OtError) =
    if left = 0 then
        None_vt()
    else let
        val stage = ot_shape_stage_of(c.domain, c.request.profile, index)
    in
        case+ ot_shape_plan{kind}{nb,m,f}(b, t, c, stage) of
        | ~PlanRejected(e) => Some_vt(e)
        | ~PlanAccepted(p) => let
                val k = ot_plan_lookup_count(p)
                val charged = ot_shape_plan_cost(p, remaining)
            in
                if not(charged) then let
                    val () = ot_plan_dispose(p)
                in
                    refused(t)
                end else if k > SZ_MAX_VALUE - start then let
                    val () = ot_plan_dispose(p)
                in
                    refused(t)
                end else let
                    val placed = rows{kind}{nb,m,f}(k, b, t, p, c, sc, stage, 0, start)
                    val () = ot_plan_dispose(p)
                in
                    if placed then
                        walk{kind}{nb,m,f}(left - 1, b, t, c, sc, index + 1, start + k, remaining)
                    else
                        refused(t)
                end
            end
    end

implement ot_shape_fill{kind}{n}{nb,m,f}(b, t, c, s, remaining) =
    walk{kind}{nb,m,f}(
        ot_shape_stage_count(c.domain, c.request.profile),
        b,
        t,
        c,
        s,
        0,
        0,
        remaining
    )
