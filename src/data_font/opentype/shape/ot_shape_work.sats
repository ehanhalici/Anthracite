staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"

(* The context of a table parsed over the first m bytes of an image: its language system is a child of them. *)
typedef OtShapeContext(kind:int,m:int) = @{
    domain = OtLayoutDomain(kind),
    request = OtShapeRequest,
    masks = OtShapeMasks,
    language = OtChildOf(m),
    required = OtRecordIndexOf,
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

fun ot_shape_stage_equal(a: OtShapeStage, b: OtShapeStage):<1> bool
fun ot_shape_context{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, m),
    domain: OtLayoutDomain(kind),
    r: OtShapeRequest,
    masks: OtShapeMasks
):<1> OtShapeContext(kind, m)
fun ot_shape_plan{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, m),
    c: &OtShapeContext(kind, m),
    stage: OtShapeStage
):<1> OtPlanRead(kind)
fun ot_shape_measure{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, m),
    c: &OtShapeContext(kind, m),
    remaining: &OtShapeBudget >> OtShapeBudget
):<1> OtShapeCount
fun ot_shape_fill{kind:int}{n:nat}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, m),
    c: &OtShapeContext(kind, m),
    s: !OtShapeSchedule(kind, n),
    remaining: &OtShapeBudget >> OtShapeBudget
):<1> Option_vt(OtError)
fun ot_shape_schedule_make{kind:int}{n:nat | n <= SZ_MAX}(
    count: int(n),
    font: FaceId,
    glyphs: OtGlyphCount
):<1> OtShapeSchedule(kind, n)
(* A slot outside the schedule is not written: false. *)
fun ot_shape_schedule_set{kind:int}{n,i:nat}(
    s: !OtShapeSchedule(kind, n),
    index: int(i),
    row: OtShapeLookup
):<!wrt> bool
fun ot_shape_plan_cost{kind:int}{n,m:nat}(
    plan: !OtStagePlan(kind, n, m),
    remaining: &OtShapeBudget >> OtShapeBudget
):<!wrt> bool
fun ot_shape_plan_selection{kind:int}{n,m,i:nat}{nb,im:nat | im <= nb; i < n}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, im),
    p: !OtStagePlan(kind, n, m),
    c: &OtShapeContext(kind, im),
    index: int(i)
):<1> GlyphSelection
