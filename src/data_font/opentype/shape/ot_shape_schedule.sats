staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
(* Schedules borrow immutable face bytes. One font-scoped GSUB/GPOS graph can
   execute many schedules without reparsing/duplicating the graph. *)
fun ot_shape_schedule_parse{kind:int}(b: !Buf,t: !OtLayoutTable(kind,0),domain: OtLayoutDomain(kind),request: OtShapeRequest,
  masks: OtShapeMasks,font: int,glyphs: int): OtShapeRead(kind)
fun ot_shape_schedule_parse_in{kind:int}{nb:nat}(b: !BufN(nb),t: !OtLayoutTable(kind,0),domain: OtLayoutDomain(kind),request: OtShapeRequest,
  masks: OtShapeMasks,font: int,glyphs: int): OtShapeRead(kind)
fun ot_shape_schedule_info{kind:int}{n:nat}(s: !OtShapeSchedule(kind,n)): OtShapeInfo
fun ot_shape_schedule_count{kind:int}{n:nat}(s: !OtShapeSchedule(kind,n)): int(n)
fun ot_shape_schedule_at{kind:int}{n,i:nat | i < n}(s: !OtShapeSchedule(kind,n),index: int(i)): OtShapeLookup
fun ot_shape_schedule_dispose{kind:int}{n:nat}(s: OtShapeSchedule(kind,n)): void
