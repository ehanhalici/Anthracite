#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "core_render/render.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/visual/visual_navigation.sats"
macdef NAVIGATION_WRAP_LINES = 8
datatype VerticalEdit = MoveUp | MoveDown | SelectUp | SelectDown
fun vertical_of(cmd: Cmd): Option_vt(VerticalEdit) =
  if is_cmd(cmd,CMD_CARET_UP) then Some_vt(MoveUp()) else if is_cmd(cmd,CMD_CARET_DOWN) then Some_vt(MoveDown())
  else if is_cmd(cmd,CMD_SELECT_UP) then Some_vt(SelectUp()) else if is_cmd(cmd,CMD_SELECT_DOWN) then Some_vt(SelectDown()) else None_vt()
fun snapshot{b:bool}(state: !option_vt(VisualRows,b)): Option_vt(VisualKey) = case+ state of
  | None_vt() => None_vt() | Some_vt(rows) => let val+ VisualRows(t,m,l,data,n,key,plans)=rows in Some_vt(key) end
fun refresh(f: !Font,r: !Rend,d: !Doc): bool = let val state=doc_visual_take(d)
  val key=snapshot(state) val ()=doc_visual_put(d,state)
in case+ key of | ~None_vt() => false | ~Some_vt(k) => let
  val mode=case+ k.projection of | VisualSource() => ViewEdit() | VisualRendered() => ViewRead()
  val lh=font_document_line_height(f,font_line_h(f)) val ()=visual_layout_prepare_deferred(f,r,d,k.width,mode)
  (* Vertical moves query the caret row and its neighbours; folded lines in
     between can still land on a placeholder row, which maps to row 0 of its line. *)
  val caret_line=doc_line_of(d,doc_caret(d))
  val near: VisualLineRange= @{first=isub(caret_line,NAVIGATION_WRAP_LINES),last=iadd(caret_line,NAVIGATION_WRAP_LINES)}
  val ()=seen_int(visual_layout_wrap_range(f,r,d,k.width,mode,near,0L))
  val height=doc_layout_mode(d,lh,if is_view_read(mode) then 1 else 0,iadd(k.width,80))
in true end end
fun move(f: !Font,d: !Doc,m: VerticalEdit,scratch: &Buf >> _): void = let
  val lh=font_document_line_height(f,font_line_h(f)) val p=visual_caret_point(f,d,0,0,0,lh,scratch)
  val y=case+ m of | MoveUp() => isub(p.y,lh) | SelectUp() => isub(p.y,lh)
    | MoveDown() => iadd(p.y,lh) | SelectDown() => iadd(p.y,lh)
  val target=visual_click_source(f,d,p.x,y,0,0,0,lh,scratch)
in case+ m of | MoveUp() => doc_set_caret_move(d,target) | MoveDown() => doc_set_caret_move(d,target)
  | SelectUp() => doc_set_caret_extend(d,target) | SelectDown() => doc_set_caret_extend(d,target) end
fun command(f: !Font,r: !Rend,d: !Doc,cmd: Cmd,scratch: &Buf >> _): Cmd =
  if not(font_text_active(f)) then cmd else case+ vertical_of(cmd) of
    | ~None_vt() => cmd | ~Some_vt(m) => if not(refresh(f,r,d)) then cmd else let val ()=move(f,d,m,scratch) in CMD_NONE() end
fun exhausted(cmd: Cmd): Cmd = let val ()=anth_die_void() in cmd end
(* In place: runs cmd on tab idx (unchanged past the end). *)
fun walk{n:nat} .<n>. (fuel: int(n),f: !Font,r: !Rend,ts: &Tabs >> _,idx: int,cmd: Cmd,scratch: &Buf >> _): Cmd =
  if fuel = 0 then exhausted(cmd) else case+ ts of
    | TNil() => cmd
    | @TCons(d,path,title,scroll,rest) =>
      if ieq(idx,0) then let val result=command(f,r,d,cmd,scratch) prval ()=fold@(ts) in result end
      else let val result=walk(fuel-1,f,r,rest,isub(idx,1),cmd,scratch) prval ()=fold@(ts) in result end
implement tabs_visual_vertical(f,r,ts,idx,cmd,scratch) = let
  var cells=ts val result=walk(airlock_nat(MAX_REC_FUEL),f,r,cells,idx,cmd,scratch)
in (cells,result) end
