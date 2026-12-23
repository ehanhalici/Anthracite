staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"

(* Schedules borrow immutable face bytes. One font-scoped GSUB/GPOS graph can
   execute many schedules without reparsing/duplicating the graph. *)
fun ot_shape_schedule_parse_of{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    domain: OtLayoutDomain(kind),
    request: OtShapeRequest,
    masks: OtShapeMasks,
    font: FaceId,
    glyphs: OtGlyphCount
):<1> OtShapeRead(kind)
fun ot_shape_schedule_info{kind:int}{n:nat}(s: !OtShapeSchedule(kind, n)):<> OtShapeInfoOf(n)
fun ot_shape_schedule_count{kind:int}{n:nat}(s: !OtShapeSchedule(kind, n)):<> int(n)
fun ot_shape_schedule_at{kind:int}{n,i:nat | i < n}(
    s: !OtShapeSchedule(kind, n),
    index: int(i)
):<> OtShapeLookup
fun ot_shape_schedule_dispose{kind:int}{n:nat}(s: OtShapeSchedule(kind, n)):<1> void
