#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "core_runtime/performance.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_paint.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/resources/private/font_storage.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "ui_workspace/visual/visual_paint.sats"
staload "ui_workspace/visual/visual_plan.sats"
fun fixed_row{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),rows: !VisualRows,i: int,range: TextRange,paint: TextPaint,
  colx: int,oy: int,scroll: int,lh: int,c: uint,scratch: &Buf >> _): int = let
  val ()=performance_note(PERF_PAINT_ROWS,1)
  val @(ok,row)=visual_rows_at(rows,i)
in if not(ok) then 0 else let
  val a=imax(range.start,row.start) val b=imin(range.finish,row.finish)
  val selected: TextRange= @{start=isub(a,row.start),finish=isub(b,row.start)}
  val sel_h=if igt(paint.height,0) then paint.height else row.height
  val operation: TextPaint= @{selection=paint.selection,range=selected,height=sel_h}
  val y=isub(iadd(oy,iadd(doc_line_y(d,row.line),iadd(row.top,imul(row.ordinal,row.height)))),scroll)
in if ilt(a,b) then visual_plan_paint(f,r,rows,i,operation,colx,y,c,scratch) else 0 end end
fun row_paint{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),rows: !VisualRows,i: int,range: TextRange,paint: TextPaint,
  colx: int,oy: int,scroll: int,lh: int,c: uint,scratch: &Buf >> _): int = let
  val @(ok,row)=visual_rows_at(rows,i)
in if not(ok) then 0 else let
  val old=font_get_px(f) val ()=font_set_px_val(f,row.px)
  val result=fixed_row(f,r,d,rows,i,range,paint,colx,oy,scroll,lh,c,scratch)
  val ()=font_set_px_val(f,old)
in result end end
(* widest: the widest row painted so far (rows paint left to right from 0). left = rows still to visit. *)
fun walk{nD1,tD1:nat}{n:nat} .<n>. (left: int(n),f: !Font,r: !Rend,d: !DocOf(nD1, tD1),rows: !VisualRows,i: int,range: TextRange,paint: TextPaint,
  colx: int,oy: int,scroll: int,lh: int,ph: int,c: uint,scratch: &Buf >> _,widest: int): int =
  if left = 0 then widest else let val @(ok,row)=visual_rows_at(rows,i)
  in if not(ok) then widest else let
    val y=isub(iadd(oy,iadd(doc_line_y(d,row.line),iadd(row.top,imul(row.ordinal,row.height)))),scroll)
  in if ige(row.start,range.finish) orelse igt(y,iadd(oy,ph)) then widest else let
    val width=if ile(doc_line_step(d,row.line),0) orelse ilt(iadd(y,row.height),oy) orelse igt(y,iadd(oy,ph)) then 0
      else row_paint(f,r,d,rows,i,range,paint,colx,oy,scroll,lh,c,scratch)
  in walk(left-1,f,r,d,rows,iadd(i,1),range,paint,colx,oy,scroll,lh,ph,c,scratch,imax(widest,width)) end end end
fun paint{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),rows: !VisualRows,a: int,b: int,operation: TextPaint,
  colx: int,oy: int,scroll: int,lh: int,ph: int,c: uint,scratch: &Buf >> _): int = let
  val @(ok_a,off_a)=visual_rows_offset(rows,a) val @(ok_b,off_b)=visual_rows_offset(rows,b)
  val range: TextRange= @{start=off_a,finish=off_b}
  val @(ok_i,i)=visual_rows_find(rows,range.start)
  val+ VisualRows(t,m,l,data,count,key,plans)=rows
in if not(ok_a andalso ok_b andalso ok_i) then 0 else walk(airlock_nat(imax(0,isub(count,i))),f,r,d,rows,i,range,operation,colx,oy,scroll,lh,ph,c,scratch,0) end
implement visual_draw_slice(f,r,d,a,b,colx,oy,scroll,lh,ph,c,scratch) = let
  val t0 = performance_now_ns()
  val state=doc_visual_take(d)
  val width=case+ state of | None_vt() => 0 | Some_vt(rows) =>
    paint(f,r,d,rows,a,b,PaintGlyphs(@{start=a,finish=b}),colx,oy,scroll,lh,ph,c,scratch)
  val ()=doc_visual_put(d,state)
  val () = performance_phase_end(PERF_PHASE_VISUAL_PAINT, t0)
in width end
implement visual_draw_selection(f,r,d,colx,oy,scroll,lh,scratch) = let
  val t0 = performance_now_ns()
  val state=doc_visual_take(d)
  val a=imin(doc_caret(d),doc_anchor(d)) val b=imax(doc_caret(d),doc_anchor(d))
  val ()=case+ state of | None_vt() => () | Some_vt(rows) => let val+ VisualRows(t,m,l,data,n,key,plans)=rows
    in seen_int(paint(f,r,d,rows,a,b,PaintSelection(@{start=a,finish=b},0),colx,oy,scroll,key.height,WORD16_MODULUS,col_sel(),scratch)) end
  val ()=doc_visual_put(d,state)
in performance_phase_end(PERF_PHASE_VISUAL_PAINT, t0) end
implement visual_draw_band(f,r,d,a,b,colx,oy,scroll,lh,ph,offset,height,c,scratch) = let
  val t0 = performance_now_ns()
  val state=doc_visual_take(d)
  val ()=case+ state of | None_vt() => () | Some_vt(rows) =>
    seen_int(paint(f,r,d,rows,a,b,PaintSelection(@{start=a,finish=b},height),colx,iadd(oy,offset),scroll,lh,ph,c,scratch))
  val ()=doc_visual_put(d,state)
in performance_phase_end(PERF_PHASE_VISUAL_PAINT, t0) end
