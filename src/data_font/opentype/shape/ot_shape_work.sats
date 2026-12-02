staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"

typedef OtShapeContext(kind:int) = @{
    domain = OtLayoutDomain(kind),
    request = OtShapeRequest,
    masks = OtShapeMasks,
    language = OtChild,
    required = OtIndex,
    requiredStage = OtShapeStage
}

(* The work budget of a schedule parse, as a number the type bounds: what is left of it is a
   natural at most the budget, so charging a plan subtracts without a check. The literal is
   OT_WORK_BUDGET (the initial value is bound to it where the budget is made). *)
stadef SHAPE_BUDGET = 268435456
typedef OtShapeBudget = [r:nat | r <= SHAPE_BUDGET] int(r)

datatype OtShapeCountKind =
      ShapeCountReady
    | ShapeCountRejected

(* The number of lookup rows of the schedules of every stage: a size when ready, 0 when rejected. *)
typedef OtShapeCount = [n:nat | n <= SZ_MAX] @{
    kind = OtShapeCountKind,
    count = int(n),
    error = OtError
}

fun ot_shape_stage_equal(a: OtShapeStage, b: OtShapeStage): bool
fun ot_shape_context{kind:int}{nb:nat}(
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    domain: OtLayoutDomain(kind),
    r: OtShapeRequest,
    masks: OtShapeMasks
): OtShapeContext(kind)
fun ot_shape_plan{kind:int}{nb:nat}(
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    c: &OtShapeContext(kind),
    stage: OtShapeStage
): OtPlanRead(kind)
fun ot_shape_measure{kind:int}{nb:nat}(
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    c: &OtShapeContext(kind),
    remaining: &OtShapeBudget >> OtShapeBudget
): OtShapeCount
fun ot_shape_fill{kind:int}{n:nat}{nb:nat}(
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    c: &OtShapeContext(kind),
    s: !OtShapeSchedule(kind, n),
    remaining: &OtShapeBudget >> OtShapeBudget
): Option_vt(OtError)
fun ot_shape_schedule_make{kind:int}{n:nat}(
    count: int(n),
    font: int,
    glyphs: int
): OtShapeSchedule(kind, n)
(* A slot outside the schedule is not written: false. *)
fun ot_shape_schedule_set{kind:int}{n,i:nat}(
    s: !OtShapeSchedule(kind, n),
    index: int(i),
    row: OtShapeLookup
): bool
fun ot_shape_plan_cost{kind:int}{n,m:nat}(
    plan: !OtStagePlan(kind, n, m),
    remaining: &OtShapeBudget >> OtShapeBudget
): bool
fun ot_shape_plan_selection{kind:int}{n,m,i:nat | i < n}{nb:nat}(
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    p: !OtStagePlan(kind, n, m),
    c: &OtShapeContext(kind),
    index: int(i)
): GlyphSelection
