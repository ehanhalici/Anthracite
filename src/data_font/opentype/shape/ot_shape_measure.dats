#include "data_font/opentype/shape/ot_shape_internal.hats"

fn ready{n:nat | n <= SZ_MAX}(count: int(n)):<> OtShapeCount =
    @{
        kind = ShapeCountReady(),
        count = count,
        error = ot_error(OtCapacity(), @{offset = 0, length = 0})
    }

fn rejected(e: OtError):<> OtShapeCount = @{kind = ShapeCountRejected(), count = 0, error = e}

(* The rows of all stages fit the work budget in bytes: the limit is a count of rows, an exact
   quotient (an unsigned division does not overflow). *)
fn rows_fit{n:nat}(count: int(n)):<> bool =
    g0uint_lte_size(i2sz(count), g0uint_div_size(i2sz(OT_WORK_BUDGET), sizeof<OtShapeLookup>))

fn refused{kind:int}{m,f:nat}(t: !OtLayoutTableAt(kind, m, f)):<> OtShapeCount = let
    val info = ot_layout_table_info(t)
in
    rejected(ot_error(OtCapacity(), info.span))
end

(* The count of the plan's lookups is added to the running total when it stays a size and its
   rows fit the budget; the plan is released before the total is judged. *)
fun walk{kind:int}{nb,m,f:nat | m <= nb}{n,c,i:nat | c <= SZ_MAX; i + n <= 9} .<n>. (
    left: int(n),
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    cx: &OtShapeContext(kind, m, f),
    index: int(i),
    count: int(c),
    remaining: &OtShapeBudget >> OtShapeBudget
):<1> OtShapeCount =
    if left = 0 then
        ready(count)
    else let
        val stage = ot_shape_stage_of(cx.domain, cx.request.profile, index)
    in
        case+ ot_shape_plan{kind}{nb,m,f}(b, t, cx, stage) of
        | ~PlanRejected(e) => rejected(e)
        | ~PlanAccepted(p) => let
                val k = ot_plan_lookup_count(p)
                val charged = ot_shape_plan_cost(p, remaining)
                val () = ot_plan_dispose(p)
            in
                if not(charged) then
                    refused(t)
                else if k > SZ_MAX_VALUE - count then
                    refused(t)
                else let
                    val next = count + k
                in
                    if rows_fit(next) then
                        walk{kind}{nb,m,f}(left - 1, b, t, cx, index + 1, next, remaining)
                    else
                        refused(t)
                end
            end
    end

implement ot_shape_measure{kind}{nb,m,f}(b, t, c, remaining) =
    walk{kind}{nb,m,f}(ot_shape_stage_count(c.domain, c.request.profile), b, t, c, 0, 0, remaining)
