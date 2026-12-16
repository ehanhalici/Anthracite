staload "data_font/text/font_text_draw.sats"

fun convert_sub{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
): int =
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

fun convert_frac{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
): int = let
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

fun convert_sqrt{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
): int = let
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

fun convert_named_cmd{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    cmd_end: int(p),
    cbuf: !Buf,
    en: int(e),
    out: &Buf >> _
): int =
    if ieq(c_strcmp(buffer_c_string(cbuf), "frac"), 0) then
        convert_frac(d, cmd_end, en, out)
    else if ieq(c_strcmp(buffer_c_string(cbuf), "sqrt"), 0) then
        convert_sqrt(d, cmd_end, en, out)
    else let
        val sym = math_cmd_lookup(buffer_c_string(cbuf))
        val () =
            if igt(c_strlen(sym), 0) then
                buffer_append_string(out, sym)
            else
                buffer_append_string(out, buffer_c_string(cbuf))
    in
        cmd_end
    end

fun convert_cmd{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
): int = let
    val cmd_end = scan_alpha_end_m(d, p, en)
in
    if cmd_end > p then let
        var cbuf: Buf = buf_make(CONVERT_CMD_CBUF_INITIAL_BYTES)
        val clen = doc_slice_buf(d, p, cmd_end, cbuf, 31)
        val fitted = buf_set_len_checked(cbuf, clen)
        val next_p =
            if fitted then
                convert_named_cmd(d, cmd_end, cbuf, en, out)
            else let
                val () = println!("event=convert_cmd status=failed reason=length_outside_capacity")
            in
                cmd_end
            end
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
): void =
    if p < e then let
        prval () = doc_bounds(d)
        val b = doc_byte_at(d, p)
    in
        if ieq(b, 92) then
            math_append_preview_m(d, cursor_next(p, e, convert_cmd(d, p + 1, e, out)), e, out)
        else if ieq(b, 94) then
            math_append_preview_m(d, cursor_next(p, e, convert_sup(d, p + 1, e, out)), e, out)
        else if ieq(b, 95) then
            math_append_preview_m(d, cursor_next(p, e, convert_sub(d, p + 1, e, out)), e, out)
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

fun draw_node_mathb{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    colx: int,
    y: int,
    lh: PxSumNat,
    colw: int,
    pen_x: &int >> _,
    pen_line: &int >> _
): void = let
    val () = pen_line := ~1
    val () = pen_x := colx
    val @(st, en) = mathb_slice_bounds(d, i)
    val mb = math_layout_measure(f, r, d, st, en, 1)
    val tw = mb.w
    val bw = imin(colw, iadd(tw, 32))
    val bx = iadd(colx, idiv(isub(colw, bw), 2))
    val tx = iadd(bx, idiv(isub(bw, tw), 2))
    val bh = imax(iadd(lh, 8), isub(doc_node_height_at(d, i), 4))
    val by = isub(y, 4)
    val base = iadd(by, iadd(idiv(isub(bh, iadd(mb.a, mb.d)), 2), mb.a))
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
            if iand(fl, FL_ERROR) != 0 then
                col_danger()
            else
                col_line()
        )
    )
    val () = math_layout_paint(f, r, d, st, en, 1, tx, base)
in
end

fun draw_leaf_effects(r: !Rend, x0: int, yy: int, tw: int, lh: PxSumNat, style: int): void =
    if igt(tw, 0) then let
        val () =
            if iand(style, STYLE_HIGH) != 0 then
                rend_rect(r, x0, yy, tw, lh, col_highbg())
            else
                ()
        val () =
            if iand(style, STYLE_LINK) != 0 then
                rend_rect(r, x0, iadd(yy, isub(lh, 2)), tw, 1, col_link())
            else
                ()
        val () =
            if iand(style, STYLE_UNDER) != 0 then
                rend_rect(r, x0, iadd(yy, isub(lh, 2)), tw, 1, col_text())
            else
                ()
        val () =
            if iand(style, STYLE_STRIKE) != 0 then
                rend_rect(r, x0, iadd(yy, idiv(lh, 2)), tw, 1, col_muted())
            else
                ()
        val () =
            if iand(style, STYLE_ERROR) != 0 then
                rend_rect(r, x0, iadd(yy, isub(lh, 2)), tw, 2, col_danger())
            else
                ()
    in
    end else
        ()

fun draw_math_text{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    x0: int,
    yy: int,
    oy: int,
    ph: int,
    lh: PxSumNat
): void =
    if ilt(iadd(yy, lh), oy) orelse igt(yy, iadd(oy, ph)) then
        ()
    else
        math_layout_paint(f, r, d, st, en, 0, x0, iadd(yy, font_asc(f)))

fun draw_leaf_math_inline{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int,
    view: ReadView,
    st: int,
    en: int,
    scratch: &Buf >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): void = let
    val mb = math_layout_measure(f, r, d, st, en, 0)
    val line = doc_line_of(d, st)
    val pl_line = pen_unpack_line(pen_line)
    val cur_row = (
        if ieq(line, pl_line) then
            pen_unpack_row(pen_line)
        else
            0
    )
    val pt = visual_offset_point(f, d, st, view.column.x, view.y, view.scroll, scratch)
    val vis = visual_layout_refresh(f, r, d)
    val yy =
        if vis then
            pt.y
        else
            isub(iadd(view.y, iadd(doc_line_y(d, line), imul(cur_row, view.lh))), view.scroll)
    val x0 = (
        if vis then
            pt.x
        else if ine(line, pl_line) then
            view.column.x
        else
            pen_x
    ): int
    val tw = mb.w
    val () = draw_math_text(f, r, d, st, en, x0, yy, view.y, view.h, view.lh)
    val () = pen_x := iadd(x0, tw)
    val () = pen_line := pen_pack(line, cur_row)
    val () = draw_leaf_effects(r, x0, yy, tw, view.lh, ast_style(d, i))
in
end

(* The list marker of an item: KMark directly under KLi. *)
fun list_mark_item{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): NodeRef = let
    val p_idx = doc_node_parent_at(d, i)
in
    if is_kind(doc_node_kind_at(d, i), KMark)
        andalso ige(p_idx, 0)
        andalso is_kind(link_kind(d, p_idx), KLi)
    then
        p_idx
    else
        ~1
end

fun in_ordered_list{nD1,tD1:nat}(d: !DocOf(nD1, tD1), li: int): bool =
    case+ node_ix(doc_node_count(d), li) of
    | @{found = true, at = x} => is_kind(parent_kind(d, x), KOl)
    | @{found = false, at = _} => false

(* "- " of a bullet item without a task box: read mode draws it as "• ". *)
fun is_bullet_mark{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): bool = let
    val li = list_mark_item(d, i)
in
    ige(li, 0) andalso not(in_ordered_list(d, li)) andalso ilt(doc_find_child(d, li, KTask), 0)
end

(* "12. " of an ordered item: read mode keeps the number as written. *)
fun is_ordered_mark{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): bool = let
    val li = list_mark_item(d, i)
in
    ige(li, 0) andalso in_ordered_list(d, li)
end

fun is_table_pipe_mark{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): bool = let
    val k = doc_node_kind_at(d, i)
    val p_k = parent_kind(d, i)
in
    is_kind(k, KMark) andalso is_kind(p_k, KTableRow)
end

(* The status byte of a task box "[x]" (the x), a space when there is none. *)
fun task_status{nD1,tD1:nat}(d: !DocOf(nD1, tD1), task: int): int =
    case+ node_ix(doc_node_count(d), task) of
    | @{found = false, at = _} => CHAR_SPACE
    | @{found = true, at = x} => let
            val st = doc_node_start_at(d, x)
        in
            case+ doc_byte_in(d, iadd(st, 1), iadd(st, 3)) of
            | @{found = true, at = b} => b
            | @{found = false, at = _} => CHAR_SPACE
        end

(* The list item a node sits in: the node itself or its nearest ancestor KLi, or ~1. A parent
   precedes its child in the node table (doc_node_add rejects a later parent), so the index
   falls each step. *)
fun enclosing_item{nD1,tD1:nat}{x:nat | x < nD1} .<x>. (
    d: !DocOf(nD1, tD1),
    x: int(x)
): [r:int | ~1 <= r; r < nD1] int(r) =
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
fun in_done_task{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): bool = let
    val li = (
        case+ node_ix(doc_node_count(d), i) of
        | @{found = false, at = _} => ~1
        | @{found = true, at = x} => enclosing_item(d, x)
    ): [r:int | r >= ~1] int(r)
in
    if ilt(li, 0) then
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
fun in_strong{nD1,tD1:nat}{x:nat | x < nD1} .<x>. (d: !DocOf(nD1, tD1), x: int(x)): bool =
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
fun leaf_face(k: NodeKind, style: int): FaceStyle =
    if is_kind(k, KMark) then
        FaceLight()
    else if iand(style, STYLE_ITALIC) != 0 then
        FaceItalic()
    else if iand(style, STYLE_STRIKE) != 0 then
        FaceLight()
    else
        FaceRegular()

(* The colour and face of a leaf by its kind and inline style, the same in both views. *)
fun leaf_look_plain{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    style: int
): LeafLook = let
    val strong = iand(style, STYLE_BOLD) != 0 andalso in_strong(d, i)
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
    else if iand(style, STYLE_LINK) != 0 then (
        if strong then
            @{color = COL_BOLD_LINK, face = face, struck = false}
        else
            @{color = col_link(), face = face, struck = false}
    ) else if iand(style, STYLE_HIGH) != 0 then
        @{color = col_hightxt(), face = leaf_face(k, style), struck = false}
    else if strong then
        @{color = COL_BOLD, face = face, struck = false}
    else if iand(style, STYLE_ITALIC) != 0 then
        @{color = col_task(), face = leaf_face(k, style), struck = false}
    else if iand(style, STYLE_STRIKE) != 0 then
        @{color = col_muted(), face = leaf_face(k, style), struck = false}
    else if iand(style, STYLE_MATH) != 0 then
        @{color = col_math(), face = leaf_face(k, style), struck = false}
    else if iand(style, STYLE_CODE) != 0 then
        @{color = col_code(), face = leaf_face(k, style), struck = false}
    else if iand(style, STYLE_HEADING) != 0 then
        @{color = col_heading(), face = leaf_face(k, style), struck = false}
    else
        @{color = kind_col(k), face = leaf_face(k, style), struck = false}
end

(* The look of a leaf on a read line: titles, list marks and completed tasks first; titles and
   completed tasks keep their own colour and are never strong. *)
fun leaf_look_read{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    style: int
): LeafLook = let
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

fun leaf_look{nD1,tD1:nat}{ix:nat | ix < nD1}(
    mode: LeafMode,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    style: int
): LeafLook =
    case+ mode of
    | LeafPlain() => leaf_look_plain(d, i, k, style)
    | LeafRead() => leaf_look_read(d, i, k, style)

(* The leaf's background and its text in col; gives where the text began, its row y and width. *)
fun draw_leaf_text{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: ReadView,
    st: int,
    en: int,
    style: int,
    face: FaceStyle,
    col: uint,
    scratch: &Buf >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): @(int, int, int) = let
    val line = doc_line_of(d, st)
    val pl_line = pen_unpack_line(pen_line)
    val cur_row = (
        if ieq(line, pl_line) then
            pen_unpack_row(pen_line)
        else
            0
    )
    val yy = isub(iadd(view.y, iadd(doc_line_y(d, line), imul(cur_row, view.lh))), view.scroll)
    val x0 = (
        if ine(line, pl_line) then
            view.column.x
        else
            pen_x
    ): int
    val () =
        if visual_layout_refresh(f, r, d) then
            visual_leaf_background(
                f,
                r,
                d,
                st,
                en,
                view.column.x,
                view.y,
                view.scroll,
                view.lh,
                view.h,
                style,
                scratch
            )
        else
            ()
    (* The leaf's face (strong, italic, light or regular) over the regular layout. *)
    val tw = draw_view_styled(f, r, d, st, en, view, face, col, scratch)
in
    @(x0, yy, tw)
end

(* The leaf's rules and inline effects, drawn over its text. *)
fun draw_leaf_rules{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: ReadView,
    st: int,
    en: int,
    style: int,
    scratch: &Buf >> _,
    at: @(int, int, int)
): void =
    if visual_layout_refresh(f, r, d) then
        visual_leaf_rules(
            f,
            r,
            d,
            st,
            en,
            view.column.x,
            view.y,
            view.scroll,
            view.lh,
            view.h,
            style,
            scratch
        )
    else
        draw_leaf_effects(r, at.0, at.1, at.2, view.lh, style)

(* A leaf: its text and effects in its look's colour and face; on a read line the strike band
   of a completed task goes between them. *)
fun draw_leaf{nD1,tD1:nat}{ix:nat | ix < nD1}(
    mode: LeafMode,
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    view: ReadView,
    st: int,
    en: int,
    scratch: &Buf >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): void = let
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
                view.column.x,
                view.y,
                view.scroll,
                view.lh,
                view.h,
                idiv(view.lh, 2),
                1,
                col_muted(),
                scratch
            )
        else
            ()
in
    draw_leaf_rules(f, r, d, view, st, en, style, scratch, at)
end

(* A stair of n squares t wide, one column and dy rows apart: the stroke of a check mark. *)
fun check_stroke{k:nat} .<k>. (
    left: int(k),
    r: !Rend,
    x: int,
    y: int,
    dy: int,
    t: int,
    c: uint
): void =
    if left = 0 then
        ()
    else let
        val () = rend_rect(r, x, y, t, t, c)
    in
        check_stroke(left - 1, r, iadd(x, 1), iadd(y, dy), dy, t, c)
    end

(* The stair length arrives as a computed size; the test makes it a natural, a negative one is rejected. *)
fun check_stair(n: int, r: !Rend, x: int, y: int, dy: int, t: int, c: uint): void = let
    val k = airlock_int(n)
in
    if k >= 0 then
        check_stroke(k, r, x, y, dy, t, c)
    else
        println!("event=check_stroke status=rejected reason=negative_length length=", n)
end

macdef TASK_BOX_MIN_PIXELS = 10
macdef TASK_BOX_MAX_PIXELS = 28
macdef TASK_BOX_LEFT_PIXELS = 2
(* The gap and left offset that stay free inside the two cells of the box. *)
macdef TASK_BOX_MARGIN_PIXELS = 6
macdef TASK_TICK_MIN_PIXELS = 2
(* A rounded corner of the box: its edges stop this far short and a stair joins them. *)
macdef TASK_BOX_CORNER_PIXELS = 4

(* The rounded corners are stairs of rects, not rend_rrect: the rects join the frame's batch,
   while a rounded rectangle flushes it, once per task on screen. *)
fun draw_open_box_edges(r: !Rend, x: int, y: int, s: int, c: uint): void = let
    val k = TASK_BOX_CORNER_PIXELS
    val span = isub(s, imul(k, 2))
    val far = isub(s, 1)
    val () = rend_rect(r, iadd(x, k), y, span, 1, c)
    val () = rend_rect(r, iadd(x, k), iadd(y, far), span, 1, c)
    val () = rend_rect(r, x, iadd(y, k), 1, span, c)
in
    rend_rect(r, iadd(x, far), iadd(y, k), 1, span, c)
end

(* One pixel of a corner, mirrored into all four corners of the box. *)
fun draw_corner_pixels(r: !Rend, x: int, y: int, s: int, dx: int, dy: int, c: uint): void = let
    val right = iadd(x, isub(isub(s, 1), dx))
    val bottom = iadd(y, isub(isub(s, 1), dy))
    val () = rend_rect(r, iadd(x, dx), iadd(y, dy), 1, 1, c)
    val () = rend_rect(r, right, iadd(y, dy), 1, 1, c)
    val () = rend_rect(r, iadd(x, dx), bottom, 1, 1, c)
in
    rend_rect(r, right, bottom, 1, 1, c)
end

fun draw_open_task_box(r: !Rend, x: int, y: int, s: int): void = let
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
fun draw_filled_box(r: !Rend, x: int, y: int, s: int, c: uint): void = let
    val k = TASK_BOX_CORNER_PIXELS
    val () = rend_rect(r, x, iadd(y, 3), s, isub(s, 6), c)
    val () = rend_rect(r, iadd(x, k - 1), y, isub(s, imul(k - 1, 2)), 1, c)
    val () = rend_rect(r, iadd(x, 1), iadd(y, 1), isub(s, 2), 2, c)
    val () = rend_rect(r, iadd(x, 1), iadd(y, isub(s, 3)), isub(s, 2), 2, c)
in
    rend_rect(r, iadd(x, k - 1), iadd(y, isub(s, 1)), isub(s, imul(k - 1, 2)), 1, c)
end

fun draw_done_task_box(r: !Rend, x: int, y: int, s: int): void = let
    val () = draw_filled_box(r, x, y, s, col_task())
    val u = imax(TASK_TICK_MIN_PIXELS, idiv(s, 12))
    val a = idiv(imul(s, 17), 100)
    val x1 = iadd(x, idiv(imul(s, 22), 100))
    val y1 = iadd(y, idiv(s, 2))
    val () = check_stair(a, r, x1, y1, 1, u, col_bg())
in
    check_stair(idiv(imul(s, 38), 100), r, iadd(x1, a), iadd(y1, a), ~1, u, col_bg())
end

(* Read view draws the "[ ]" of a task as a small rounded box: a thin outline when the status is a
   space, filled with a check mark for any other status. The box sits in the two cells
   the projection leaves for the three bytes; the box and its gap stay inside the hit area. *)
fun draw_task_box{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    status: int,
    oy: int,
    scroll: int,
    lh: PxSumNat,
    colx: int,
    scratch: &Buf >> _
): void = let
    val p0 = visual_offset_point(f, d, st, colx, oy, scroll, scratch)
    val p1 = visual_offset_point(f, d, en, colx, oy, scroll, scratch)
    val room = isub(isub(p1.x, p0.x), TASK_BOX_MARGIN_PIXELS)
    val wanted = imin(TASK_BOX_MAX_PIXELS, imin(idiv(imul(lh, 3), 5), room))
    val s = imax(TASK_BOX_MIN_PIXELS, wanted)
    val x = iadd(p0.x, TASK_BOX_LEFT_PIXELS)
    val y = iadd(p0.y, idiv(isub(lh, s), 2))
in
    if ieq(status, CHAR_SPACE) then
        draw_open_task_box(r, x, y, s)
    else
        draw_done_task_box(r, x, y, s)
end
