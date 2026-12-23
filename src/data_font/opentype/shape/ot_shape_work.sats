staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"

(* The context of a table of f features parsed over the first m bytes of an image: its language system is a
   child of them and the required feature a row of the table's list. *)
typedef OtShapeContext(kind:int,m:int,f:int) = @{
    domain = OtLayoutDomain(kind),
    request = OtShapeRequest,
    masks = OtShapeMasks,
    language = OtLanguageOf(m),
    required = OtRecordIndexOf(f),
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
fun ot_shape_context{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    domain: OtLayoutDomain(kind),
    r: OtShapeRequest,
    masks: OtShapeMasks
):<1> OtShapeContext(kind, m, f)
fun ot_shape_plan{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    c: &OtShapeContext(kind, m, f),
    stage: OtShapeStage
):<1> OtPlanReadAt(kind, f)
fun ot_shape_measure{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    c: &OtShapeContext(kind, m, f),
    remaining: &OtShapeBudget >> OtShapeBudget
):<1> OtShapeCount
fun ot_shape_fill{kind:int}{n:nat}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    c: &OtShapeContext(kind, m, f),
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
fun ot_shape_plan_cost{kind:int}{n,m,f:nat}(
    plan: !OtStagePlanAt(kind, n, m, f),
    remaining: &OtShapeBudget >> OtShapeBudget
):<!wrt> bool
fun ot_shape_plan_selection{kind:int}{n,m,i:nat}{nb,im,f:nat | im <= nb; i < n}(
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, im, f),
    p: !OtStagePlanAt(kind, n, m, f),
    c: &OtShapeContext(kind, im, f),
    index: int(i)
):<1> GlyphSelection
