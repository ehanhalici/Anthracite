(* Where an embed is drawn: a bar at its left edge and its text one line height right of the
   bar. Drawing, measuring, selection and navigation all take these from here. *)
macdef EMBED_BAR_WIDTH_PIXELS = 3
macdef EMBED_RIGHT_PADDING_PIXELS = 16

(* Columns of the leading spaces and tabs of the line holding node i, before
   the node (a tab moves to the next multiple of 4). *)
fun indent_cols_m{k:nat} .<k>. (left: int(k), d: !Doc, p: int, e: int, col: int): int =
    if left = 0 then
        col
    else
        case+ doc_byte_in(d, p, e) of
        | @{found = true, at = b} =>
            if ieq(b, CHAR_SPACE) then
                indent_cols_m(left - 1, d, iadd(p, 1), e, iadd(col, 1))
            else if ieq(b, CHAR_TAB) then
                indent_cols_m(left - 1, d, iadd(p, 1), e, imul(iadd(idiv(col, 4), 1), 4))
            else
                col
        | @{found = false, at = _} => col

fun line_indent_columns{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): int = let
    val st = doc_node_start_at(d, i)
    val ls = doc_line_start(d, doc_line_of(d, st))
    val width = airlock_int(isub(st, ls))
in
    if width > 0 then (
        if ige(ls, 0) then
            indent_cols_m(width, d, ls, st, 0)
        else
            0
    ) else
        0
end

(* From the bar to the text, and from the column of a list item or quote to the bar. *)
fun embed_inset(f: !Font): int = font_line_h(f)

implement embed_box_indent(f, r, d, i) =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = false, at = _} => 0
    | @{found = true, at = nx} => let
            val space = font_width(f, r, c_str_ptr(" "), 1)
            val marked = doc_node_on_list_line(d, i) orelse doc_node_in_quote(d, i)
            val offset = if marked then embed_inset(f) else 0
        in
            iadd(imul(line_indent_columns(d, nx), space), offset)
        end

implement embed_text_x(f, box_x) = iadd(box_x, embed_inset(f))

implement embed_text_width(f, r, parent) = let
    val margin =
        if font_text_active(f) then
            iadd(embed_inset(f), EMBED_RIGHT_PADDING_PIXELS)
        else
            UI_GUTTER_WIDTH
    val width = airlock_int(isub(parent, margin))
in
    (* clamp: a box narrower than its own margins still lays its text out in one pixel *)
    if width >= 1 then width else 1
end

(* How far left of the box the view of an embedded document starts, so that the editor column
   draw_nodes derives from that view is the text of the embed. An embed's text fills its box:
   the column is the widest (the box is narrower than its parent's column). *)
fun embed_view_shift(f: !Font, r: !Rend, width: int): int =
    isub(editor_colx(f, r, 0, width, TEXT_COLUMNS_MAX_VALUE), embed_inset(f))
