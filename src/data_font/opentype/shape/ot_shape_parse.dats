#include "data_font/opentype/shape/ot_shape_internal.hats"
fun filled{nb:nat}{kind:int}{n:nat}(b: !BufN(nb),t: !OtLayoutTable(kind,0),c: OtShapeContext(kind),s: OtShapeSchedule(kind,n),
  remaining: &int >> int): OtShapeRead(kind) =
  case+ ot_shape_fill_in(b,t,c,s,remaining) of | ~None_vt() => ShapeAccepted(s)
    | ~Some_vt(e) => let val ()=ot_shape_schedule_dispose(s) in ShapeRejected(e) end
fun measured{nb:nat}{kind:int}(b: !BufN(nb),t: !OtLayoutTable(kind,0),c: OtShapeContext(kind),font: int,glyphs: int): OtShapeRead(kind) = let
  var remaining: int=OT_WORK_BUDGET
  val count=ot_shape_measure_in(b,t,c,remaining)
in case+ count.kind of | ShapeCountRejected() => ShapeRejected(count.error)
  | ShapeCountReady() => let val n=airlock_int(count.count) in
    if n >= 0 then filled(b,t,c,ot_shape_schedule_make(n,font,glyphs),remaining)
    else let val info=ot_layout_info(t)
      val ()=println! ("event=ot_shape_schedule status=rejected reason=negative_lookup_count")
    in ShapeRejected(ot_error(OtCapacity(),info.span)) end end end
implement ot_shape_schedule_parse_in(b,t,domain,r,masks,font,glyphs) =
  if ilt(font,0) orelse not(ot_glyph_domain_valid(glyphs)) orelse not(ot_shape_masks_valid(masks))
  then let val info=ot_layout_info(t) in ShapeRejected(ot_error(OtReference(),info.span)) end
  else measured(b,t,ot_shape_context_in(b,t,domain,r,masks),font,glyphs)
implement ot_shape_schedule_parse(b,t,domain,r,masks,font,glyphs) = let
  val () = buf_index_borrow(b)
  val r = ot_shape_schedule_parse_in(b,t,domain,r,masks,font,glyphs)
  val () = buf_unindex_borrow(b)
in r end
