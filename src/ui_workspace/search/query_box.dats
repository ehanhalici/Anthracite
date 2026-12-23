#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"
staload "flag.sats"
staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/caret/caret_step.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/resources/font_paint.sats"
staload "core_render/render.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_menu.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "ui_workspace/visual/visual_navigation.sats"
staload "ui_workspace/visual/visual_plan.sats"
staload "ui_workspace/search/ui_search.sats"
staload "ui_workspace/search/query_box.sats"

(* The box keeps 8 pixels to each side of the panel; its text starts after the magnifier and ends
   6 pixels before its edge. *)
macdef QUERY_BOX_LEFT = 8
macdef QUERY_BOX_MARGINS = 16
macdef QUERY_TEXT_LEFT = 28
macdef QUERY_TEXT_RIGHT = 6
(* Above the first row and below the last one. *)
macdef QUERY_TEXT_TOP = 4
macdef QUERY_CARET_WIDTH = 2

(* clamp: a panel narrower than the box's paddings still gets a one-pixel column *)
fn text_width(panel_w: PxPos):<> PxPos =
    max(1, panel_w - QUERY_BOX_MARGINS - QUERY_TEXT_LEFT - QUERY_TEXT_RIGHT)

implement query_rows(f, query, panel_w) = visual_text_rows(f, query, text_width(panel_w))

(* The row of a caret; 0 when the query is empty. *)
fn caret_row(rows: !VisualRows, caret: Nat):<1> RowCount = let
    val @{found = _, at = at} = visual_rows_find(rows, caret)
in
    at
end

implement query_row_count(rows) = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
in
    count
end

(* Where a caret stands in its row's column. *)
typedef CaretX = [x:int | x >= COLX_MIN] int(x)

(* The x of a caret in the row: a caret before the row reads as its start. *)
fn caret_x(
    f: !Font,
    rows: !VisualRows,
    index: RowCount,
    row: VisualRow,
    left: PxNat,
    caret: Nat,
    scratch: &Buf >> _
):<1> CaretX = let
    val at = max(0, caret - row.start)
    val hit = visual_plan_query(f, rows, index, left, QueryCaret(at), scratch)
in
    hit.base + hit.value
end

(* The top of a drawn row: the box starts inside the panel and its rows end inside the box. *)
typedef RowY = [y:pos | y <= PX_SUM_MAX + 2 * PX_MAX + 8] int(y)

(* The text column: its left edge, its width, the height of a row and where a row's text starts in
   it. *)
typedef Column = @{
    left = PxNat,
    width = PxPos,
    line = PxSumPos,
    inset = PxSum,
    ink = QueryInk
}

fn draw_caret(r: !Rend, col: Column, x: CaretX, y: RowY):<1> void = let
    (* clamp: after blanks that hang past the column the caret stays at its edge *)
    val at = min(x, col.left + col.width - QUERY_CARET_WIDTH)
in
    rend_rect(r, at, y + 1, QUERY_CARET_WIDTH, max(2, col.line - 2), col.ink.caret)
end

fn draw_row(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    index: RowCount,
    row: VisualRow,
    sel: LineSelection,
    col: Column,
    y: RowY,
    scratch: &Buf >> _
):<1> void = let
    val span = text_span(sel.caret, sel.mark)
    val from = max(0, span.start - row.start)
    val to = max(from, min(row.finish, span.finish) - row.start)
    val selected = PaintSelection(@{start = from, finish = to}, col.line + 2)
    val () =
        if from < to then
            (* the painted width is not needed: every row starts at the column *)
            seen_int(visual_plan_paint(
                f,
                r,
                rows,
                index,
                selected,
                col.left,
                y - 1,
                col.ink.selection,
                scratch
            ))
        else
            ()
in
    (* the painted width is not needed: every row starts at the column *)
    seen_int(visual_plan_paint(
        f,
        r,
        rows,
        index,
        PaintWhole,
        col.left,
        y + col.inset,
        col.ink.text,
        scratch
    ))
end

(* A row, or ~1 for none (the box without the focus has no caret). *)
typedef RowOrNone = [r:int | ~1 <= r; r <= VISUAL_ROW_MAX_S] int(r)

(* The rows from index on while room is left for a whole one; the caret is drawn in its row. *)
fun draw_rows
    {i,c:nat | i <= c; c <= VISUAL_ROW_MAX_S}
    {m:nat}
    {y:pos | y + m <= PX_SUM_MAX + 2 * PX_MAX + 8}
    .<c-i>.
(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    index: int(i),
    count: int(c),
    sel: LineSelection,
    caret_at: RowOrNone,
    col: Column,
    room: int(m),
    y: int(y),
    scratch: &Buf >> _
):<1> void = let
    val line = col.line
in
    if index >= count then
        ()
    else if room < line then
        ()
    else let
        val @(ok, row) = visual_rows_at(rows, index)
        val () =
            if ok then let
                val () = draw_row(f, r, rows, index, row, sel, col, y, scratch)
            in
                if index = caret_at then
                    draw_caret(
                        r,
                        col,
                        caret_x(f, rows, index, row, col.left, sel.caret, scratch),
                        y
                    )
                else
                    ()
            end else
                ()
    in
        draw_rows(f, r, rows, index + 1, count, sel, caret_at, col, room - line, y + line, scratch)
    end
end

(* The first row shown: the caret's row is the last one while it is past the box. *)
fn first_shown(
    rows: !VisualRows,
    caret: Nat,
    shown: QueryRowsShown,
    is_focused: Toggle
):<1> RowCount =
    if is_on(is_focused) then
        max(0, caret_row(rows, caret) - (shown - 1))
    else
        0

fn draw_text(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    sel: LineSelection,
    g: SearchGeometry,
    col: Column,
    y: [y:pos | y <= PX_MAX + 4] int(y),
    is_focused: Toggle,
    placeholder: string,
    scratch: &Buf >> _
):<1> void = let
    val count = query_row_count(rows)
    val first = first_shown(rows, sel.caret, g.queryRows, is_focused)
    val caret_at = (
        if is_on(is_focused) then
            caret_row(rows, sel.caret)
        else
            ~1
    ): RowOrNone
    val room = max(0, g.queryHeight - 2 * QUERY_TEXT_TOP)
in
    if count = 0 then (
        if is_on(is_focused) then
            draw_caret(r, col, col.left, y)
        else
            draw_s(f, r, col.left, y + col.inset, placeholder, col.ink.placeholder)
    ) else if first <= count then
        draw_rows(f, r, rows, first, count, sel, caret_at, col, room, y, scratch)
    else
        ()
end

implement query_box_draw(
    f,
    r,
    rows,
    sel,
    g,
    ink,
    panel_w,
    panel_h,
    is_focused,
    placeholder,
    scratch
) = let
    val top = g.queryTop
in
    if top <= panel_h then let
        val col: Column = @{
            left = QUERY_BOX_LEFT + QUERY_TEXT_LEFT,
            width = text_width(panel_w),
            line = g.queryLine,
            inset = px_half(g.queryLine - font_line_h(f)),
            ink = ink
        }
        val (pf_clip | outer) =
            rend_clip_push(r, col.left, top + 2, col.width, max(1, g.queryHeight - 4))
        val () = draw_text(
            f,
            r,
            rows,
            sel,
            g,
            col,
            top + QUERY_TEXT_TOP,
            is_focused,
            placeholder,
            scratch
        )
    in
        rend_clip_pop(pf_clip | r, outer)
    end else
        ()
end

(* The offset under x in a row. The end of a wrapped row is the start of the next one, where the
   caret would be drawn: there it goes before the row's last character instead. *)
fn offset_under(
    f: !Font,
    query: !Buf,
    rows: !VisualRows,
    index: RowCount,
    x: CaretX,
    scratch: &Buf >> _
):<1> Option_vt(Nat) = let
    val @(ok, row) = visual_rows_at(rows, index)
in
    if ok then let
        val hit = visual_plan_query(f, rows, index, 0, QueryClick(x), scratch)
        val n = buf_len(query)
        val at = min(n, row.start + hit.value)
        val @{found = found, at = seen} = visual_rows_find(rows, at)
    in
        if found andalso seen > index then
            Some_vt(utf8_back(query, at))
        else
            Some_vt(at)
    end else
        None_vt()
end

(* The row above or below index; None at the first and the last row. *)
fn row_beside(edit: VerticalEdit, index: RowCount, count: RowCount):<> Option_vt(RowCount) = let
    val above = (if index > 0 then index - 1 else count): RowCount
    val below = min(index + 1, count)
    val beside = (
        case+ edit of
        | MoveUp() => above
        | SelectUp() => above
        | MoveDown() => below
        | SelectDown() => below
    ): RowCount
in
    if beside < count then
        Some_vt(beside)
    else
        None_vt()
end

(* Where the caret goes from its row. *)
fn caret_beside(
    f: !Font,
    query: !Buf,
    rows: !VisualRows,
    caret: Nat,
    edit: VerticalEdit,
    scratch: &Buf >> _
):<1> Nat = let
    val index = caret_row(rows, caret)
    val @(ok, row) = visual_rows_at(rows, index)
in
    case+ row_beside(edit, index, query_row_count(rows)) of
    | ~None_vt() => caret
    | ~Some_vt(beside) =>
        if ok then let
            val x = caret_x(f, rows, index, row, 0, caret, scratch)
        in
            case+ offset_under(f, query, rows, beside, x, scratch) of
            | ~Some_vt(at) => at
            | ~None_vt() => caret
        end else
            caret
end

implement query_vertical(f, query, sel, panel_w, edit, scratch) = let
    val caret = edit_line_caret(query, sel)
    val mark = edit_line_mark(query, sel)
    val rows = query_rows(f, query, panel_w)
    val target = caret_beside(f, query, rows, caret, edit, scratch)
    val () = visual_rows_dispose(rows)
    val kept = (
        case+ edit of
        | MoveUp() => target
        | MoveDown() => target
        | SelectUp() => mark
        | SelectDown() => mark
    ): Nat
in
    sel := @{caret = target, mark = kept}
end
