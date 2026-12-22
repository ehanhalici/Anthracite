(* Where an embed is drawn: a bar at its left edge and its text one line height right of the
   bar. Drawing, measuring, selection and navigation all take these from here. *)
macdef EMBED_BAR_WIDTH_PIXELS = 3
macdef EMBED_RIGHT_PADDING_PIXELS = 16

(* A count of columns, not followed past PX_MAX (a tab may step 3 over it): that many columns are
   as wide as the widest indent of a box (embed_box_indent). *)
typedef IndentColumns = [c:nat | c <= PX_MAX + 3] int(c)

(* Columns of the leading spaces and tabs of the line holding node i, before
   the node (a tab moves to the next multiple of 4). *)
fun indent_cols_m{k,p:nat | p + k <= I32_MAX} .<k>. (
    left: int(k),
    d: !Doc,
    p: int(p),
    e: DocPos,
    col: IndentColumns
):<1> IndentColumns =
    if left = 0 then
        col
    else if col >= PX_MAX_VALUE then
        col
    else
        case+ doc_byte_in(d, p, e) of
        | @{found = true, at = b} =>
            if ieq(b, CHAR_SPACE) then
                indent_cols_m(left - 1, d, p + 1, e, col + 1)
            else if ieq(b, CHAR_TAB) then
                indent_cols_m(left - 1, d, p + 1, e, step_start(col, 4) + 4)
            else
                col
        | @{found = false, at = _} => col

fn line_indent_columns{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix)
):<1> IndentColumns = let
    val st = doc_node_start_at(d, i)
    val ls = doc_line_start(d, doc_line_of(d, st))
in
    if st > ls then
        indent_cols_m(st - ls, d, ls, st, 0)
    else
        0
end

(* From the bar to the text, and from the column of a list item or quote to the bar. *)
fn embed_inset(f: !Font):<1> PxNat = font_line_h(f)

(* A width as a screen coordinate: exact within PX_MAX, else cut there. *)
fn px_cut{w:nat}(w: llint(w)):<> PxNat =
    if w <= llint_of_int(PX_MAX_VALUE) then
        int_of_llint(w)
    else
        PX_MAX_VALUE

implement embed_box_indent(f, r, d, i) = let
    val space = font_width(f, r, c_str_ptr(" "), 1)
    val marked = doc_node_on_list_line(d, i) orelse doc_node_in_quote(d, i)
    val offset = (if marked then embed_inset(f) else 0): PxNat
in
    px_cut(docpx_rows(line_indent_columns(d, i), space) + llint_of_int(offset))
end

implement embed_text_x(f, box_x) = box_x + embed_inset(f)

implement embed_text_width(f, r, parent) = let
    val margin = (
        if font_text_active(f) then
            embed_inset(f) + EMBED_RIGHT_PADDING_PIXELS
        else
            UI_GUTTER_WIDTH
    ): Nat
in
    (* a box no wider than its own margins still lays its text out in one pixel *)
    if parent > margin then parent - margin else 1
end

(* The width of an embed's frame inside a column colw wide, its left edge indent right of the
   column's: at least one pixel. *)
fn embed_frame_width(colw: PxNat, indent: PxNat):<> PxPos = max(1, colw - indent)

fn embed_box_width(ox: BoxX, pw: Px, box_x: BoxX):<> PxPos =
    max(1, min(column_w(pw), ox + pw - box_x))

(* The top of an embed's frame: a little above the row its text starts at. *)
typedef EmbedFrameY = [y:int | ~WINDOW_Y_MAX - PX_MAX <= y; y <= WINDOW_Y_MAX] int(y)

(* Where an embed node is drawn and hit: the frame (x, y, w, h), the row its text starts at
   (contenty), the column the child document is cached at (colw) and the width its text is laid
   out at (textw). With shaped text the frame is as wide as the document's column and the text
   narrows by the embed's margins; without it the frame fits the pane and the text takes the
   pane's column less the gutter. l is the embed level of the document the node is in. *)
typedef EmbedBoxAt(l:int) = @{
    x = BoxXAt(l),
    y = EmbedFrameY,
    w = PxPos,
    h = WindowH,
    contenty = WindowY,
    colw = PxPos,
    textw = PxPos
}

(* The embed box of node i of d, whose row starts at y in the text column colx of a pane at ox,
   pw wide; h is the node's height and lh the document's line height. *)
fn embed_box{nD1,tD1:nat}{ix:nat | ix < nD1}{l:nat | l <= EMBED_LEVEL_MAX}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    ox: BoxX,
    pw: Px,
    colx: TextXAt(l),
    y: WindowY,
    h: WindowH,
    lh: PxSumNat
):<1> EmbedBoxAt(l) = let
    val indent = embed_box_indent(f, r, d, i)
    val x = colx + indent
in
    if font_text_active(f) then let
        val w = embed_frame_width(doc_visual_width(d), indent)
    in
        @{
            x = x,
            y = y - EMBED_FRAME_INSET_PIXELS,
            w = w,
            h = max(lh + EMBED_FRAME_PADDING_PIXELS, h),
            contenty = y,
            colw = w,
            textw = embed_text_width(f, r, w)
        }
    end else let
        val w = embed_box_width(ox, pw, x)
        val textw = embed_text_width(f, r, column_w(pw))
    in
        @{
            x = x,
            y = y - EMBED_FRAME_INSET_PIXELS,
            w = w,
            h = max(lh + EMBED_FRAME_PADDING_PIXELS, h),
            contenty = y,
            colw = textw,
            textw = textw
        }
    end
end

(* Whether x lies in the frame of embed node i of d, d drawn as for embed_box. The blank space of
   the pane beside a frame is no part of the embed. *)
fn embed_frame_holds{nD1,tD1:nat}{ix:nat | ix < nD1}{l:nat | l <= EMBED_LEVEL_MAX}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    ox: BoxX,
    pw: Px,
    colx: TextXAt(l),
    x: CaretX
):<1> bool = let
    val box = embed_box{..}{..}{l}(f, r, d, i, ox, pw, colx, 0, 0, font_line_h(f))
in
    ige(x, box.x) andalso x < box.x + box.w
end

implement embed_box_text_width(f, r, d, i, ox, pw, colx) = let
    val box = embed_box{..}{..}{EMBED_LEVEL_MAX}(f, r, d, i, ox, pw, colx, 0, 0, font_line_h(f))
in
    box.textw
end
