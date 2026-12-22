#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "core_render/render.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/visual/visual_navigation.sats"

macdef NAVIGATION_WRAP_LINES = 8

(* The first line of the window around the caret line: clamp, a caret within 8 lines of the
   document start has a window clipped to line 0. *)
fn window_first{l:nat}(line: int(l)):<> [f:nat | f <= l] int(f) =
    if line >= NAVIGATION_WRAP_LINES then
        line - NAVIGATION_WRAP_LINES
    else
        0

implement visual_vertical_of(cmd) =
    if is_cmd(cmd, CMD_CARET_UP) then
        Some_vt(MoveUp())
    else if is_cmd(cmd, CMD_CARET_DOWN) then
        Some_vt(MoveDown())
    else if is_cmd(cmd, CMD_SELECT_UP) then
        Some_vt(SelectUp())
    else if is_cmd(cmd, CMD_SELECT_DOWN) then
        Some_vt(SelectDown())
    else
        None_vt()

implement visual_vertical_cmd(cmd) =
    is_cmd(cmd, CMD_CARET_UP)
        orelse is_cmd(cmd, CMD_CARET_DOWN)
        orelse is_cmd(cmd, CMD_SELECT_UP)
        orelse is_cmd(cmd, CMD_SELECT_DOWN)

fn snapshot{b:bool}(state: !option_vt(VisualRows, b)):<> Option_vt(VisualKey) =
    case+ state of
    | None_vt() => None_vt()
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, key, plans) = rows
        in
            Some_vt(key)
        end

fn refresh{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1)):<1> bool = let
    val state = doc_visual_take(d)
    val key = snapshot(state)
    val () = doc_visual_put(d, state)
in
    case+ key of
    | ~None_vt() => false
    | ~Some_vt(k) => let
            val mode =
                case+ k.projection of
                | VisualSource() => ViewEdit()
                | VisualRendered() => ViewRead()
            val lh = font_pane_document_line_px(f, font_line_h(f))
            val () = visual_layout_prepare_deferred(f, r, d, k.width, mode)
            (* Vertical moves query the caret row and its neighbours; folded lines in
     between can still land on a placeholder row, which maps to row 0 of its line. *)
            val caret_line = doc_line_of(d, doc_caret(d))
            val near: VisualLineRange = @{
                first = window_first(caret_line),
                last = caret_line + NAVIGATION_WRAP_LINES
            }
            (* lines shaped: the move only needs the rows to exist, not how many were shaped *)
            val () = seen_int(visual_layout_wrap_range(f, r, d, k.width, mode, near))
            val height =
                doc_layout_clocked(f, d, lh, if is_view_read(mode) then On else Off, k.width + 80)
        in
            true
        end
end

fn move{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    m: VerticalEdit,
    scratch: &Buf >> _
):<1> void = let
    val lh = font_pane_document_line_px(f, font_line_h(f))
    val p = visual_caret_point(f, d, 0, 0, 0LL, lh, scratch)
    (* the view starts at the caret's row: the row is at y = 0, its neighbours one line away *)
    val caret_row = visual_caret_row(d)
    val y =
        case+ m of
        | MoveUp() => 0 - lh
        | SelectUp() => 0 - lh
        | MoveDown() => lh
        | SelectDown() => lh
    val target = visual_click_source(f, d, p.x, y, 0, 0, caret_row.y, lh, scratch)
in
    case+ m of
    | MoveUp() => doc_set_caret_move(d, target)
    | MoveDown() => doc_set_caret_move(d, target)
    | SelectUp() => doc_set_caret_extend(d, target)
    | SelectDown() => doc_set_caret_extend(d, target)
end

fn command{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    cmd: Cmd,
    scratch: &Buf >> _
):<1> Cmd =
    if not(font_text_active(f)) then
        cmd
    else
        case+ visual_vertical_of(cmd) of
        | ~None_vt() => cmd
        | ~Some_vt(m) =>
            if not(refresh(f, r, d)) then
                cmd
            else let
                val () = move(f, d, m, scratch)
                val () = doc_request_follow(d)
            in
                CMD_NONE()
            end

(* In place: runs cmd on tab k, counted down along the list (unchanged past the end). *)
fun walk{n,k:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &TabList(n) >> TabList(n),
    k: int(k),
    cmd: Cmd,
    scratch: &Buf >> _
):<1> Cmd =
    case+ ts of
    | TNil() => cmd
    | @TCons(d, path, title, scroll, rest) =>
        if k = 0 then let
            val result = command(f, r, d, cmd, scratch)
            prval () = fold@(ts)
        in
            result
        end else let
            val result = walk(f, r, rest, k - 1, cmd, scratch)
            prval () = fold@(ts)
        in
            result
        end

(* A negative idx names no tab: the command passes through, as past the end. *)
implement tabs_visual_vertical(f, r, ts, idx, cmd, scratch) = let
    val k = tab_ix(idx)
in
    if k >= 0 then let
        var cells = ts
        val result = walk(f, r, cells, k, cmd, scratch)
    in
        (cells, result)
    end else
        (ts, cmd)
end
