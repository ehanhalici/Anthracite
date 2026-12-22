staload "data_font/text/font_text_draw.sats"

fn convert_sub{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
):<1> [q:int | p <= q; q <= e] int(q) =
    if p >= en then
        p
    else if doc_byte_at(d, p) = CHAR_LBRACE then let
        prval () = doc_bounds(d)
        val close = find_brace_close_m(d, p + 1, en, 1)
        val () = convert_sub_run_m(d, p + 1, close, out)
    in
        brace_after(en, close)
    end else
        math_script_scalar(d, p, en, out, ScriptSub())

fn convert_frac{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
):<1> [q:int | p <= q; q <= e] int(q) = let
    prval () = doc_bounds(d)
    val p0 = math_skip_sp_m(d, p, en)
in
    if p0 >= en then
        p0
    else if doc_byte_at(d, p0) <> CHAR_LBRACE then
        p0
    else let
        val c1 = find_brace_close_m(d, p0 + 1, en, 1)
        val p1 = math_skip_sp_m(d, brace_after(en, c1), en)
    in
        if p1 >= en then
            p0
        else if doc_byte_at(d, p1) = CHAR_LBRACE then let
            val c2 = find_brace_close_m(d, p1 + 1, en, 1)
            val () = buffer_append_string(out, "(")
            val () = math_append_preview(d, p0 + 1, c1, out)
            val () = buffer_append_string(out, ") / (")
            val () = math_append_preview(d, p1 + 1, c2, out)
            val () = buffer_append_string(out, ")")
        in
            brace_after(en, c2)
        end else
            p0
    end
end

fn convert_sqrt{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
):<1> [q:int | p <= q; q <= e] int(q) = let
    prval () = doc_bounds(d)
    val () = buffer_append_string(out, "√")
    val p0 = math_skip_sp_m(d, p, en)
in
    if p0 >= en then
        p0
    else if doc_byte_at(d, p0) = CHAR_LBRACE then let
        val c = find_brace_close_m(d, p0 + 1, en, 1)
        val () = buffer_append_string(out, "(")
        val () = math_append_preview(d, p0 + 1, c, out)
        val () = buffer_append_string(out, ")")
    in
        brace_after(en, c)
    end else
        p0
end

fn convert_named_cmd{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    cmd_end: int(p),
    cbuf: !Buf,
    en: int(e),
    out: &Buf >> _
):<1> [q:int | p <= q; q <= e] int(q) =
    if ieq(c_strcmp(buffer_c_string(cbuf), "frac"), 0) then
        convert_frac(d, cmd_end, en, out)
    else if ieq(c_strcmp(buffer_c_string(cbuf), "sqrt"), 0) then
        convert_sqrt(d, cmd_end, en, out)
    else let
        val sym = math_cmd_lookup(buffer_c_string(cbuf))
        val () =
            if not(cstr_is_empty(sym)) then
                buffer_append_string(out, sym)
            else
                buffer_append_string(out, buffer_c_string(cbuf))
    in
        cmd_end
    end

fn convert_cmd{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
):<1> [q:int | p <= q; q <= e] int(q) = let
    val cmd_end = scan_alpha_end_m(d, p, en)
in
    if cmd_end > p then let
        var cbuf: Buf = buf_make(CONVERT_CMD_CBUF_INITIAL_BYTES)
        val () = doc_slice_head(d, p, cmd_end, 31, cbuf)
        val next_p = convert_named_cmd(d, cmd_end, cbuf, en, out)
        val () = buf_free(cbuf)
    in
        next_p
    end else if p < en then let
        prval () = doc_bounds(d)
        val b = doc_byte_at(d, p)
        val () =
            if b = 44 then
                buffer_append_string(out, " ")
            else
                buf_push(out, b)
    in
        p + 1
    end else
        p
end

fun math_append_preview_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    out: &Buf >> _
):<1> void =
    if p < e then let
        prval () = doc_bounds(d)
        val b = doc_byte_at(d, p)
    in
        if ieq(b, 92) then
            math_append_preview_m(d, convert_cmd(d, p + 1, e, out), e, out)
        else if ieq(b, 94) then
            math_append_preview_m(d, convert_sup(d, p + 1, e, out), e, out)
        else if ieq(b, 95) then
            math_append_preview_m(d, convert_sub(d, p + 1, e, out), e, out)
        else if ieq(b, 123) orelse ieq(b, 125) then
            math_append_preview_m(d, p + 1, e, out)
        else (
            buf_push(out, b);
            math_append_preview_m(d, p + 1, e, out)
        )
    end else
        ()

implement math_append_preview(d, st, en, out) = let
    val span = span_in(doc_text_len(d), st, en)
in
    if span.start >= 0 then
        math_append_preview_m(d, span.start, span.finish, out)
    else
        ()
end

fn draw_node_mathb{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    colx: TextX,
    y: WindowY,
    lh: PxSumNat,
    colw: PxNat
):<1> void = let
    val span = mathb_slice_bounds(d, i)
    val mb = math_layout_measure(f, r, d, span, MathDisplay())
    val tw = mb.w
    val bw = min(colw, tw + 32)
    val bx = colx + px_half(colw - bw)
    val tx = bx + px_half(bw - tw)
    val bh = max(lh + 8, docpx_height(doc_node_extent_at(d, i)) - 4)
    val by = y - 4
    (* the baseline: the formula is centred in its box *)
    val base = docpx_window(y, llint_of_int(px_half(bh - (mb.a + mb.d)) + mb.a - 4), 0LL)
    val fl = doc_node_flags_at(d, i)
    val () = rend_rect(r, bx, by, bw, bh, col_side())
    val () = ui_draw_border(
        r,
        bx,
        by,
        bw,
        bh,
        1,
        (
            if anth_iand(fl, FL_ERROR) != 0 then
                col_danger()
            else
                col_line()
        )
    )
    val () = math_layout_paint(f, r, d, span, MathDisplay(), pen_of(tx), base)
in
end

(* Where a leaf's text starts when it goes on after the leaf before it, or at the column. *)
typedef LeafX = [x:int | ~PEN_MAX <= x; x <= TEXT_X_MAX(EMBED_LEVEL_MAX)] int(x)

fn draw_leaf_effects(
    r: !Rend,
    x0: LeafX,
    yy: WindowY,
    tw: RowPixels,
    lh: PxSumNat,
    style: StyleBits
):<1> void =
    if igt(tw, 0) then let
        val () =
            if anth_iand(style, STYLE_HIGH) != 0 then
                rend_rect(r, x0, yy, tw, lh, col_highbg())
            else
                ()
        val () =
            if anth_iand(style, STYLE_LINK) != 0 then
                rend_rect(r, x0, yy + (lh - 2), tw, 1, col_link())
            else
                ()
        val () =
            if anth_iand(style, STYLE_UNDER) != 0 then
                rend_rect(r, x0, yy + (lh - 2), tw, 1, col_text())
            else
                ()
        val () =
            if anth_iand(style, STYLE_STRIKE) != 0 then
                rend_rect(r, x0, yy + quotient(lh, 2), tw, 1, col_muted())
            else
                ()
        val () =
            if anth_iand(style, STYLE_ERROR) != 0 then
                rend_rect(r, x0, yy + (lh - 2), tw, 2, col_danger())
            else
                ()
    in
    end else
        ()

fn draw_math_text{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    span: SpanIn(tD1),
    x0: PenPos,
    yy: WindowY,
    oy: WindowY,
    ph: WindowH,
    lh: PxSumNat
):<1> void =
    if yy + lh < oy then
        ()
    else if llint_of_int(yy) > llint_of_int(oy) + llint_of_int(ph) then
        ()
    else
        math_layout_paint(f, r, d, span, MathInline(), x0, yy + font_asc(f))

fn draw_leaf_math_inline{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    view: ReadView,
    st: DocPos,
    en: DocPos,
    scratch: &Buf >> _,
    pen_x: &PenPos >> _,
    pen_line: &DocLine >> _
):<1> void = let
    val span = span_in(doc_text_len(d), st, en)
    val mb = math_layout_measure(f, r, d, span, MathInline())
    val line = doc_line_of(d, st)
    val pt = visual_offset_point(f, d, st, view.column.x, view.y, view.scroll, scratch)
    val vis = visual_layout_refresh(f, r, d)
    val yy = (
        if vis then
            pt.y
        else
            docpx_window(view.y, doc_line_top(d, line), view.scroll)
    ): WindowY
    val x0 = (
        if vis then
            pen_of(pt.x)
        else if ine(line, pen_line) then
            pen_of(view.column.x)
        else
            pen_x
    ): PenPos
    val tw = mb.w
    val () = draw_math_text(f, r, d, span, x0, yy, view.y, view.h, view.lh)
    val () = pen_x := pen_of(x0 + tw)
    val () = pen_line := line
    val () = draw_leaf_effects(r, x0, yy, tw, view.lh, ast_style(d, i))
in
end

(* The list marker of an item: KMark directly under KLi. *)
fn list_mark_item{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix)
):<1> NodeRefOf(nD1) = let
    val p_idx = doc_node_parent_at(d, i)
in
    if is_kind(doc_node_kind_at(d, i), KMark) andalso is_kind(link_kind(d, p_idx), KLi) then
        p_idx
    else
        ~1
end

fn in_ordered_list{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), li: int(ix)):<1> bool =
    is_kind(parent_kind(d, li), KOl)

(* "- " of a bullet item without a task box: read mode draws it as "• ". *)
fn is_bullet_mark{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)):<1> bool = let
    val li = list_mark_item(d, i)
in
    if li < 0 then
        false
    else
        not(in_ordered_list(d, li)) andalso doc_find_child(d, li, KTask) < 0
end

(* "12. " of an ordered item: read mode keeps the number as written. *)
fn is_ordered_mark{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)):<1> bool = let
    val li = list_mark_item(d, i)
in
    if li < 0 then false else in_ordered_list(d, li)
end

fn is_table_pipe_mark{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix)
):<1> bool = let
    val k = doc_node_kind_at(d, i)
    val p_k = parent_kind(d, i)
in
    is_kind(k, KMark) andalso is_kind(p_k, KTableRow)
end

(* The status byte of a task box "[x]" (the x), a space when there is none. *)
fn task_status{nD1,tD1:nat}(d: !DocOf(nD1, tD1), task: NodeRefOf(nD1)):<1> DocByte =
    if task < 0 then
        CHAR_SPACE
    else let
        val st = doc_node_start_at(d, task)
    in
        (* a box that starts outside the text has no status byte *)
        case+ text_ix(doc_text_len(d), st) of
        | @{found = false, at = _} => CHAR_SPACE
        | @{found = true, at = q} => let
                prval () = doc_bounds(d)
            in
                case+ doc_byte_in(d, q + 1, q + 3) of
                | @{found = true, at = b} => b
                | @{found = false, at = _} => CHAR_SPACE
            end
    end

(* The list item a node sits in: the node itself or its nearest ancestor KLi, or ~1. A parent
   precedes its child in the node table (doc_node_add rejects a later parent), so the index
   falls each step. *)
fun enclosing_item{nD1,tD1:nat}{x:nat | x < nD1} .<x>. (
    d: !DocOf(nD1, tD1),
    x: int(x)
):<1> [r:int | ~1 <= r; r < nD1] int(r) =
    if is_kind(doc_node_kind_at(d, x), KLi) then
        x
    else let
        val p = doc_node_parent_at(d, x)
    in
        if p < 0 then
            ~1
        else if p < x then
            enclosing_item(d, p)
        else
            ~1
    end

(* The item text of a completed task ("- [x] ..."): read view draws it struck through and muted. *)
fn in_done_task{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)):<1> bool = let
    val li = enclosing_item(d, i)
in
    if li < 0 then
        false
    else let
        val b = task_status(d, doc_find_child(d, li, KTask))
    in
        ieq(b, CHAR_LOWER_X) orelse ieq(b, CHAR_LOWER_X - 32)
    end
end

(* Node x or one of its ancestors is bold emphasis (a table header row also carries the bold
   style, but no KBold). A parent precedes its child in the node table, so the index falls
   each step. *)
fun in_strong{nD1,tD1:nat}{x:nat | x < nD1} .<x>. (d: !DocOf(nD1, tD1), x: int(x)):<1> bool =
    if is_kind(doc_node_kind_at(d, x), KBold) then
        true
    else let
        val p = doc_node_parent_at(d, x)
    in
        if p < 0 then
            false
        else if p < x then
            in_strong(d, p)
        else
            false
    end

(* How a leaf is looked up and drawn: an edited line shows plain colours, a read line adds
   titles, list marks and completed tasks. *)
datatype LeafMode =
    | LeafPlain
    | LeafRead

(* What the ladder decides for one leaf. face: the face its glyphs are drawn in
   (FaceStyle): a leaf that takes the bold colour (a strong run proper, not its marks, tags,
   highlights or footnote text) is strong; emphasis is italic; Markdown marks and struck text
   (~~...~~) are light; everything else is regular. Shaping and advances stay the regular
   face's, so the face changes no width. struck: the item text of a completed task (not its
   mark): read view lays a strike band over it. *)
typedef LeafLook = @{
    color = uint,
    face = FaceStyle,
    struck = bool
}

(* The face of a leaf that is not strong: marks and struck text light, emphasis italic. *)
fn leaf_face(k: NodeKind, style: StyleBits):<1> FaceStyle =
    if is_kind(k, KMark) then
        FaceLight()
    else if anth_iand(style, STYLE_ITALIC) != 0 then
        FaceItalic()
    else if anth_iand(style, STYLE_STRIKE) != 0 then
        FaceLight()
    else
        FaceRegular()

(* The colour and face of a leaf by its kind and inline style, the same in both views. *)
fn leaf_look_plain{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    style: StyleBits
):<1> LeafLook = let
    val strong = anth_iand(style, STYLE_BOLD) != 0 andalso in_strong(d, i)
    (* Strong wins over the other faces: strong emphasis, or a strong struck run, is drawn strong. *)
    val face = (
        if strong then
            FaceStrong()
        else
            leaf_face(k, style)
    ): FaceStyle
in
    if is_kind(k, KMark) then
        @{color = col_muted(), face = leaf_face(k, style), struck = false}
    else if is_kind(k, KTag) then
        @{color = col_tag(), face = leaf_face(k, style), struck = false}
    else if is_kind(parent_kind(d, i), KFnInline) then
        @{color = col_link(), face = leaf_face(k, style), struck = false}
    else if anth_iand(style, STYLE_LINK) != 0 then (
        if strong then
            @{color = COL_BOLD_LINK, face = face, struck = false}
        else
            @{color = col_link(), face = face, struck = false}
    ) else if anth_iand(style, STYLE_HIGH) != 0 then
        @{color = col_hightxt(), face = leaf_face(k, style), struck = false}
    else if strong then
        @{color = COL_BOLD, face = face, struck = false}
    else if anth_iand(style, STYLE_ITALIC) != 0 then
        @{color = col_task(), face = leaf_face(k, style), struck = false}
    else if anth_iand(style, STYLE_STRIKE) != 0 then
        @{color = col_muted(), face = leaf_face(k, style), struck = false}
    else if anth_iand(style, STYLE_MATH) != 0 then
        @{color = col_math(), face = leaf_face(k, style), struck = false}
    else if anth_iand(style, STYLE_CODE) != 0 then
        @{color = col_code(), face = leaf_face(k, style), struck = false}
    else if anth_iand(style, STYLE_HEADING) != 0 then
        @{color = col_heading(), face = leaf_face(k, style), struck = false}
    else
        @{color = kind_col(k), face = leaf_face(k, style), struck = false}
end

(* The look of a leaf on a read line: titles, list marks and completed tasks first; titles and
   completed tasks keep their own colour and are never strong. *)
fn leaf_look_read{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    style: StyleBits
):<1> LeafLook = let
    val title = title_color(d, i, k)
    val struck = not(is_kind(k, KMark)) andalso in_done_task(d, i)
in
    if title.found then
        @{color = title.color, face = leaf_face(k, style), struck = struck}
    else if is_bullet_mark(d, i) orelse is_ordered_mark(d, i) then
        @{color = col_task(), face = leaf_face(k, style), struck = struck}
    else if struck then
        @{color = col_muted(), face = leaf_face(k, style), struck = struck}
    else let
        val plain = leaf_look_plain(d, i, k, style)
    in
        @{color = plain.color, face = plain.face, struck = struck}
    end
end

fn leaf_look{nD1,tD1:nat}{ix:nat | ix < nD1}(
    mode: LeafMode,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    style: StyleBits
):<1> LeafLook =
    case+ mode of
    | LeafPlain() => leaf_look_plain(d, i, k, style)
    | LeafRead() => leaf_look_read(d, i, k, style)

(* The leaf's background and its text in col; gives where the text began, its row y and width. *)
fn draw_leaf_text{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: ReadView,
    st: DocPos,
    en: DocPos,
    style: StyleBits,
    face: FaceStyle,
    col: uint,
    scratch: &Buf >> _,
    pen_x: &PenPos >> _,
    pen_line: &DocLine >> _
):<1> @(LeafX, WindowY, RowPixels) = let
    val line = doc_line_of(d, st)
    val yy = docpx_window(view.y, doc_line_top(d, line), view.scroll)
    val x0 = (
        if ine(line, pen_line) then
            view.column.x
        else
            pen_x
    ): LeafX
    val () =
        if visual_layout_refresh(f, r, d) then
            visual_leaf_background(f, r, d, st, en, read_place(view), view.lh, style, scratch)
        else
            ()
    (* The leaf's face (strong, italic, light or regular) over the regular layout. *)
    val tw = draw_view_styled(f, r, d, st, en, view, face, col, scratch)
in
    @(x0, yy, tw)
end

(* The leaf's rules and inline effects, drawn over its text. *)
fn draw_leaf_rules{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: ReadView,
    st: DocPos,
    en: DocPos,
    style: StyleBits,
    scratch: &Buf >> _,
    at: @(LeafX, WindowY, RowPixels)
):<1> void =
    if visual_layout_refresh(f, r, d) then
        visual_leaf_rules(f, r, d, st, en, read_place(view), style, scratch)
    else
        draw_leaf_effects(r, at.0, at.1, at.2, view.lh, style)

(* A leaf: its text and effects in its look's colour and face; on a read line the strike band
   of a completed task goes between them. *)
fn draw_leaf{nD1,tD1:nat}{ix:nat | ix < nD1}(
    mode: LeafMode,
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    view: ReadView,
    st: DocPos,
    en: DocPos,
    scratch: &Buf >> _,
    pen_x: &PenPos >> _,
    pen_line: &DocLine >> _
):<1> void = let
    val style = ast_style(d, i)
    val look = leaf_look(mode, d, i, k, style)
    val at = draw_leaf_text(
        f,
        r,
        d,
        view,
        st,
        en,
        style,
        look.face,
        look.color,
        scratch,
        pen_x,
        pen_line
    )
    val () =
        if look.struck andalso visual_layout_refresh(f, r, d) then
            visual_draw_band(
                f,
                r,
                d,
                st,
                en,
                read_place(view),
                quotient(view.lh, 2),
                1,
                col_muted(),
                scratch
            )
        else
            ()
in
    draw_leaf_rules(f, r, d, view, st, en, style, scratch, at)
end

macdef TASK_BOX_MIN_PIXELS = 10
macdef TASK_BOX_MAX_PIXELS = 28
macdef TASK_BOX_LEFT_PIXELS = 2
(* The gap and left offset that stay free inside the two cells of the box. *)
macdef TASK_BOX_MARGIN_PIXELS = 6
macdef TASK_TICK_MIN_PIXELS = 2
(* A rounded corner of the box: its edges stop this far short and a stair joins them. *)
macdef TASK_BOX_CORNER_PIXELS = 4

(* The side of the box, and a place or a size inside it. *)
typedef TaskBoxSide = [s:int | 10 <= s; s <= 28] int(s)
(* The top of a box: its row's place in the window, and the box centred in the row. *)
stadef TASK_BOX_Y_MAX = WINDOW_Y_MAX + PX_SUM_MAX
typedef TaskBoxY = [v:int | ~TASK_BOX_Y_MAX <= v; v <= TASK_BOX_Y_MAX] int(v)
typedef TaskBoxPart = [v:int | ~28 <= v; v <= 56] int(v)

(* The left edge of a box: just right of the caret position its row draws the task at. *)
typedef TaskBoxX = [v:int | COLX_MIN <= v; v <= BASE_X_MAX + SZ_MAX + 2] int(v)

(* A rectangle dx right of and dy below the box's corner (x, y). *)
fn task_rect(
    r: !Rend,
    x: TaskBoxX,
    y: TaskBoxY,
    dx: TaskBoxPart,
    dy: TaskBoxPart,
    w: TaskBoxPart,
    h: TaskBoxPart,
    c: uint
):<1> void = rend_rect(r, x + dx, y + dy, w, h, c)

(* A stair of k squares t wide, one column and step rows apart: the stroke of a check mark. *)
fun check_stroke{k,a,b:nat}{e:int | ~1 <= e; e <= 1; a + k <= 56; k <= b; b + k <= 56} .<k>. (
    left: int(k),
    r: !Rend,
    x: TaskBoxX,
    y: TaskBoxY,
    dx: int(a),
    dy: int(b),
    step: int(e),
    t: TaskBoxPart,
    c: uint
):<1> void =
    if left = 0 then
        ()
    else let
        val () = task_rect(r, x, y, dx, dy, t, t, c)
    in
        check_stroke(left - 1, r, x, y, dx + 1, dy + step, step, t, c)
    end

(* The rounded corners are stairs of rects, not rend_rrect: the rects join the frame's batch,
   while a rounded rectangle flushes it, once per task on screen. *)
fn draw_open_box_edges(r: !Rend, x: TaskBoxX, y: TaskBoxY, s: TaskBoxSide, c: uint):<1> void = let
    val k = TASK_BOX_CORNER_PIXELS
    val span = s - k * 2
    val far = s - 1
    val () = task_rect(r, x, y, k, 0, span, 1, c)
    val () = task_rect(r, x, y, k, far, span, 1, c)
    val () = task_rect(r, x, y, 0, k, 1, span, c)
in
    task_rect(r, x, y, far, k, 1, span, c)
end

(* One pixel of a corner, mirrored into all four corners of the box. *)
fn draw_corner_pixels(
    r: !Rend,
    x: TaskBoxX,
    y: TaskBoxY,
    s: TaskBoxSide,
    dx: natLte(3),
    dy: natLte(3),
    c: uint
):<1> void = let
    val right = s - 1 - dx
    val bottom = s - 1 - dy
    val () = task_rect(r, x, y, dx, dy, 1, 1, c)
    val () = task_rect(r, x, y, right, dy, 1, 1, c)
    val () = task_rect(r, x, y, dx, bottom, 1, 1, c)
in
    task_rect(r, x, y, right, bottom, 1, 1, c)
end

fn draw_open_task_box(r: !Rend, x: TaskBoxX, y: TaskBoxY, s: TaskBoxSide):<1> void = let
    val c = col_fm()
    val () = draw_open_box_edges(r, x, y, s, c)
    val () = draw_corner_pixels(r, x, y, s, 0, 3, c)
    val () = draw_corner_pixels(r, x, y, s, 1, 2, c)
    val () = draw_corner_pixels(r, x, y, s, 1, 1, c)
    val () = draw_corner_pixels(r, x, y, s, 2, 1, c)
in
    draw_corner_pixels(r, x, y, s, 3, 0, c)
end

(* A filled box with the outline's corners: three inset rows at the top and at the bottom. *)
fn draw_filled_box(r: !Rend, x: TaskBoxX, y: TaskBoxY, s: TaskBoxSide, c: uint):<1> void = let
    val inset = TASK_BOX_CORNER_PIXELS - 1
    val () = task_rect(r, x, y, 0, 3, s, s - 6, c)
    val () = task_rect(r, x, y, inset, 0, s - inset * 2, 1, c)
    val () = task_rect(r, x, y, 1, 1, s - 2, 2, c)
    val () = task_rect(r, x, y, 1, s - 3, s - 2, 2, c)
in
    task_rect(r, x, y, inset, s - 1, s - inset * 2, 1, c)
end

(* The check mark: a short stair down to the right, then a longer one up to the right. *)
fn draw_done_task_box(r: !Rend, x: TaskBoxX, y: TaskBoxY, s: TaskBoxSide):<1> void = let
    val () = draw_filled_box(r, x, y, s, col_task())
    val u = max(TASK_TICK_MIN_PIXELS, s / 12)
    val a = s * 17 / 100
    val dx = s * 22 / 100
    val dy = s / 2
    val () = check_stroke(a, r, x, y, dx, dy, 1, u, col_bg())
in
    check_stroke(s * 38 / 100, r, x, y, dx + a, dy + a, ~1, u, col_bg())
end

(* Read view draws the "[ ]" of a task as a small rounded box: a thin outline when the status is a
   space, filled with a check mark for any other status. The box sits in the two cells
   the projection leaves for the three bytes; the box and its gap stay inside the hit area. *)
fn draw_task_box{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: DocPos,
    en: DocPos,
    status: DocByte,
    oy: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    colx: ColX,
    scratch: &Buf >> _
):<1> void = let
    val p0 = visual_offset_point(f, d, st, colx, oy, scroll, scratch)
    val p1 = visual_offset_point(f, d, en, colx, oy, scroll, scratch)
    val room = p1.x - p0.x - TASK_BOX_MARGIN_PIXELS
    val wanted = min(TASK_BOX_MAX_PIXELS, min(lh * 3 / 5, room))
    val s = max(TASK_BOX_MIN_PIXELS, wanted)
    val x = p0.x + TASK_BOX_LEFT_PIXELS
    val y = p0.y + px_half(lh - s)
in
    if ieq(status, CHAR_SPACE) then
        draw_open_task_box(r, x, y, s)
    else
        draw_done_task_box(r, x, y, s)
end
