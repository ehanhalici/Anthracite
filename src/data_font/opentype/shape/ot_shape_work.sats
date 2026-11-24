staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
typedef OtShapeContext(kind:int) = @{domain=OtLayoutDomain(kind),request=OtShapeRequest,masks=OtShapeMasks,language=OtChild,required=OtIndex,requiredStage=OtShapeStage}
datatype OtShapeCountKind = ShapeCountReady | ShapeCountRejected
typedef OtShapeCount = @{kind=OtShapeCountKind,count=int,error=OtError}
fun ot_shape_stage_equal(a: OtShapeStage,b: OtShapeStage): bool
fun ot_shape_context{kind:int}(b: !Buf,t: !OtLayoutTable(kind,0),domain: OtLayoutDomain(kind),r: OtShapeRequest,masks: OtShapeMasks): OtShapeContext(kind)
fun ot_shape_context_in{kind:int}{nb:nat}(b: !BufN(nb),t: !OtLayoutTable(kind,0),domain: OtLayoutDomain(kind),r: OtShapeRequest,masks: OtShapeMasks): OtShapeContext(kind)
fun ot_shape_plan{kind:int}(b: !Buf,t: !OtLayoutTable(kind,0),c: OtShapeContext(kind),stage: OtShapeStage): OtPlanRead(kind)
fun ot_shape_plan_in{kind:int}{nb:nat}(b: !BufN(nb),t: !OtLayoutTable(kind,0),c: OtShapeContext(kind),stage: OtShapeStage): OtPlanRead(kind)
fun ot_shape_measure{kind:int}(b: !Buf,t: !OtLayoutTable(kind,0),c: OtShapeContext(kind),remaining: &int >> int): OtShapeCount
fun ot_shape_measure_in{kind:int}{nb:nat}(b: !BufN(nb),t: !OtLayoutTable(kind,0),c: OtShapeContext(kind),remaining: &int >> int): OtShapeCount
fun ot_shape_fill{kind:int}{n:nat}(b: !Buf,t: !OtLayoutTable(kind,0),c: OtShapeContext(kind),s: !OtShapeSchedule(kind,n),
  remaining: &int >> int): Option_vt(OtError)
fun ot_shape_fill_in{kind:int}{n:nat}{nb:nat}(b: !BufN(nb),t: !OtLayoutTable(kind,0),c: OtShapeContext(kind),s: !OtShapeSchedule(kind,n),
  remaining: &int >> int): Option_vt(OtError)
fun ot_shape_schedule_make{kind:int}{n:nat}(count: int(n),font: int,glyphs: int): OtShapeSchedule(kind,n)
(* A slot outside the schedule is not written: false. *)
fun ot_shape_schedule_set{kind:int}{n:nat}(s: !OtShapeSchedule(kind,n),index: int,row: OtShapeLookup): bool
fun ot_shape_plan_cost{kind:int}{n,m:nat}(plan: !OtStagePlan(kind,n,m),remaining: &int >> int): bool
fun ot_shape_plan_selection{kind:int}{n,m,i:nat | i < n}(b: !Buf,t: !OtLayoutTable(kind,0),p: !OtStagePlan(kind,n,m),
  c: OtShapeContext(kind),index: int(i)): GlyphSelection
fun ot_shape_plan_selection_in{kind:int}{n,m,i:nat | i < n}{nb:nat}(b: !BufN(nb),t: !OtLayoutTable(kind,0),p: !OtStagePlan(kind,n,m),
  c: OtShapeContext(kind),index: int(i)): GlyphSelection
