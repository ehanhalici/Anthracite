#include "data_font/native/shape/native_shape_internal.hats"
implement native_shape_pos_plan_in(b,t,info) = case+ t of
  | NativePosMissing() => NativePosPlanAccepted(NativePosNoPlan())
  | NativePosTables(table,g) => (case+ ot_shape_schedule_parse_in(b,table,OtPositioning(),info.request,info.masks,info.face.font,info.face.glyphs) of
    | ~ShapeRejected(e) => NativePosPlanRejected(e)
    | ~ShapeAccepted(s) => NativePosPlanAccepted(NativePosPlan(s)))
implement native_shape_pos_plan(b,t,info) = let
  val () = buf_index_borrow(b)
  val r = native_shape_pos_plan_in(b,t,info)
  val () = buf_unindex_borrow(b)
in r end
implement native_shape_pos_plan_dispose(t) = case+ t of | ~NativePosNoPlan() => ()
  | ~NativePosPlan(s) => ot_shape_schedule_dispose(s)
