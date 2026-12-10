staload "data_font/text/font_text_draw.sats"

fun draw_leaf_styled{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    oy: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    colx: int,
    scratch: &Buf >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    viewmode: ViewMode
): void = let
    val flags = doc_node_flags_at(d, i)
    val st0 = doc_node_start_at(d, i)
    val is_read =
        doc_line_is_preview(d, if is_view_read(viewmode) then 1 else 0, doc_line_of(d, st0))
    val hide_mark =
        is_kind(k, KMark)
            andalso not(is_bullet_mark(d, i))
            andalso not(is_ordered_mark(d, i))
            andalso not(is_table_pipe_mark(d, i))
    val skip =
        is_read
            andalso (hide_mark
                orelse is_kind(k, KLinkDest)
                orelse is_kind(k, KLinkTitle)
                orelse iand(flags, FL_READ_HIDDEN) != 0)
in
    if skip then
        ()
    else let
        val st = (
            if is_read andalso is_kind(k, KEscape) then
                iadd(st0, 1)
            else
                st0
        )
        val en = doc_node_end_at(d, i)
        val p_k = parent_kind(d, i)
    in
        if is_read andalso is_kind(k, KTask) then
            draw_task_box(f, r, d, st, en, task_status(d, i), oy, scroll, lh, colx, scratch)
        else if is_read andalso is_kind(p_k, KMath) then
            draw_leaf_math_inline(
                f,
                r,
                d,
                i,
                oy,
                ph,
                scroll,
                lh,
                colx,
                st,
                en,
                scratch,
                pen_x,
                pen_line
            )
        else if is_read then
            draw_leaf_read(
                f,
                r,
                d,
                i,
                k,
                oy,
                ph,
                scroll,
                lh,
                colx,
                st,
                en,
                scratch,
                pen_x,
                pen_line
            )
        else
            draw_leaf_edit(
                f,
                r,
                d,
                i,
                k,
                oy,
                ph,
                scroll,
                lh,
                colx,
                st,
                en,
                scratch,
                pen_x,
                pen_line
            )
    end
end

(* The width of two spaces: the indent a nested quote or callout is drawn at. *)
fun indent_width(f: !Font, r: !Rend, scratch: &Buf >> _): int = let
    val () = buffer_clear(scratch)
    val () = buffer_append_string(scratch, "  ")
    val slen = buf_len(scratch)
in
    font_width_buf(f, r, scratch, slen)
end

fun draw_container_box{nD1,tD1:nat}{ix:nat | ix < nD1}(
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    colx: int,
    y: int,
    h: int,
    lh: PxSumNat,
    colw: int,
    iw: int
): void =
    if is_kind(k, KQuote) then let
        val x0 = iadd(isub(colx, 8), imul(container_depth(d, i), iw))
    in
        rend_rect(r, x0, y, 3, imax(h, lh), col_quote())
    end else if is_kind(k, KCallout) then let
        val x0 = iadd(isub(colx, 8), imul(container_depth(d, i), iw))
        val hh = imax(h, lh)
        (* clamp: in a narrow pane a deeply nested callout starts past the column end and has no width *)
        val () = rend_rect(r, x0, y, imax(0, isub(iadd(colx, colw), x0)), hh, callout_tint(d, i))
    in
        rend_rect(r, x0, y, 3, hh, callout_color(d, i))
    end else if is_kind(k, KFm) then
        rend_rect(r, colx, y, colw, imax(h, lh), col_surface())
    else if is_kind(k, KCode) orelse is_kind(k, KMathBlock) then let
        val fl = doc_node_flags_at(d, i)
        val () = rend_rect(r, colx, y, colw, imax(h, lh), col_codebg())
    in
        if iand(fl, FL_ERROR) != 0 then
            rend_rect(r, colx, y, 3, imax(h, lh), col_danger())
        else
            ()
    end else
        ()

fun draw_raw_block_prefix{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    colx: int,
    oy: int,
    scroll: int,
    lh: PxSumNat,
    ph: int,
    scratch: &Buf >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): void =
    if is_kind(k, KQuote) then let
        val st = doc_node_start_at(d, i)
        val cs = doc_node_cstart_at(d, i)
    in
        if ige(st, 0) andalso igt(cs, st) then
            (* the drawn width is not needed here *)
            seen_int(draw_view_slice(
                f,
                r,
                d,
                st,
                cs,
                colx,
                oy,
                scroll,
                lh,
                ph,
                col_muted(),
                scratch,
                pen_x,
                pen_line
            ))
        else
            ()
    end else let
        val p_k = parent_kind(d, i)
    in
        if is_kind(p_k, KCallout) then let
            val st = doc_node_start_at(d, i)
            val ls = doc_line_start(d, doc_line_of(d, st))
        in
            if ige(ls, 0) andalso igt(st, ls) then
                (* the drawn width is not needed here *)
                seen_int(draw_view_slice(
                    f,
                    r,
                    d,
                    ls,
                    st,
                    colx,
                    oy,
                    scroll,
                    lh,
                    ph,
                    col_muted(),
                    scratch,
                    pen_x,
                    pen_line
                ))
            else
                ()
        end else
            ()
    end

fun draw_node_content{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    colx: int,
    y: int,
    h: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    cols: TextColumns
): void = let
    val line = doc_line_of(d, doc_node_start_at(d, i))
    val prev_line = doc_line_is_preview(d, if is_view_read(viewmode) then 1 else 0, line)
    val () =
        if not(prev_line) then
            draw_raw_block_prefix(f, r, d, i, k, colx, oy, scroll, lh, ph, scratch, pen_x, pen_line)
        else
            ()
in
    if is_heading(k) then
        draw_node_heading(d, i, colx, y, py, pa, pen_x, pen_line)
    else if is_kind(k, KHr) andalso prev_line then (
        pen_line := ~1;
        pen_x := colx;
        rend_rect(r, colx, iadd(y, 4), editor_colw(f, r, ox, pw, cols), 2, col_line())
    ) else if is_kind(k, KTableDelim) andalso prev_line then (
        pen_line := ~1;
        pen_x := colx;
        (* the drawn width is not needed here *)
        seen_int(draw_view_slice(
            f,
            r,
            d,
            doc_node_start_at(d, i),
            doc_node_end_at(d, i),
            colx,
            oy,
            scroll,
            lh,
            ph,
            col_line(),
            scratch,
            pen_x,
            pen_line
        ))
    ) else if is_kind(k, KImage) andalso prev_line then
        draw_node_image(
            f,
            r,
            d,
            i,
            editor_colw(f, r, ox, pw, cols),
            colx,
            y,
            h,
            vault,
            c,
            pen_x,
            pen_line
        )
    else if is_kind(k, KEmbed) andalso prev_line then
        draw_node_embed(
            f,
            r,
            d,
            i,
            ox,
            oy,
            pw,
            ph,
            scroll,
            colx,
            y,
            h,
            lh,
            vault,
            c,
            scratch,
            pen_x,
            pen_line
        )
    else if is_kind(k, KMathb) andalso prev_line then
        draw_node_mathb(f, r, d, i, colx, y, lh, editor_colw(f, r, ox, pw, cols), pen_x, pen_line)
    else if kind_is_leaf(k) then
        draw_leaf_styled(
            f,
            r,
            d,
            i,
            k,
            oy,
            ph,
            scroll,
            lh,
            colx,
            scratch,
            pen_x,
            pen_line,
            viewmode
        )
    else let
        val iw = (
            if is_kind(k, KQuote) orelse is_kind(k, KCallout) then
                indent_width(f, r, scratch)
            else
                0
        )
    in
        draw_container_box(r, d, i, k, colx, y, h, lh, editor_colw(f, r, ox, pw, cols), iw)
    end
end

fun draw_node{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    hovy: int,
    cols: TextColumns
): void = let
    val k = doc_node_kind_at(d, i)
    val y = isub(iadd(oy, doc_node_y_at(d, i)), scroll)
    val h = doc_node_height_at(d, i)
    val colx = editor_colx(f, r, ox, pw, cols)
    val p_k = parent_kind(d, i)
    val in_read = doc_line_is_preview(
        d,
        if is_view_read(viewmode) then 1 else 0,
        doc_line_of(d, doc_node_start_at(d, i))
    )
    val skip =
        is_on(doc_node_hidden_at(d, i))
            orelse (in_read
                andalso (is_kind(p_k, KImage)
                    orelse is_kind(p_k, KEmbed)
                    orelse is_kind(p_k, KMathb)))
in
    if skip then
        ()
    else let
        val () = draw_arrow(f, r, d, i, k, colx, y, imax(lh, h), hovy, viewmode)
    in
        draw_node_content(
            f,
            r,
            d,
            i,
            k,
            ox,
            oy,
            pw,
            ph,
            scroll,
            lh,
            colx,
            y,
            h,
            vault,
            c,
            scratch,
            py,
            pa,
            pen_x,
            pen_line,
            viewmode,
            cols
        )
    end
end

(* The node count is read once: draw_node takes the document read-only. *)
fun draw_nodes_m{nD1,tD1:nat}{i:nat | i <= nD1} .<nD1-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    i: int(i),
    nn: int(nD1),
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    hovy: int,
    cols: TextColumns
): void =
    if i < nn then let
        prval () = doc_bounds(d)
        val y = doc_node_y_at(d, i)
    in
        if igt(y, iadd(scroll, iadd(ph, 64))) then
            ()
        else let
            val () = draw_node(
                f,
                r,
                d,
                i,
                ox,
                oy,
                pw,
                ph,
                scroll,
                lh,
                vault,
                c,
                scratch,
                py,
                pa,
                pen_x,
                pen_line,
                viewmode,
                hovy,
                cols
            )
        in
            draw_nodes_m(
                f,
                r,
                d,
                ox,
                oy,
                pw,
                ph,
                scroll,
                lh,
                vault,
                c,
                scratch,
                i + 1,
                nn,
                py,
                pa,
                pen_x,
                pen_line,
                viewmode,
                hovy,
                cols
            )
        end
    end else
        ()

fun draw_nodes_impl{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    i: int,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    hovy: int,
    cols: TextColumns
): void = let
    val sn = doc_node_count(d)
    (* the first node drawn is parsed once against the node table (span_in) *)
    val from = span_in(sn, i, sn)
in
    if from.start >= 0 then
        draw_nodes_m(
            f,
            r,
            d,
            ox,
            oy,
            pw,
            ph,
            scroll,
            lh,
            vault,
            c,
            scratch,
            from.start,
            sn,
            py,
            pa,
            pen_x,
            pen_line,
            viewmode,
            hovy,
            cols
        )
    else
        ()
end

(* The width of the "> " prefix of the line [s, e) of the text: past the leading spaces, a ">"
   and the one space after it. *)
fun quote_prefix_in{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    s: int(s),
    e: int(e)
): [w:nat] int(w) = let
    prval () = doc_bounds(d)
    val [p:int] p = skip_spaces_m(d, s, e)
in
    if p < e then (
        if doc_byte_at(d, p) = CHAR_GT then let
            val next_p = (
                if p + 1 < e then (
                    if doc_byte_at(d, p + 1) = CHAR_SPACE then
                        p + 2
                    else
                        p + 1
                ) else
                    p + 1
            ): [n:int | p < n; n <= e] int(n)
        in
            next_p - s
        end else
            0
    ) else
        0
end

(* A span that is not one of the text (span_in) has no prefix. *)
implement line_quote_prefix(d, ls, le) = let
    val span = span_in(doc_text_len(d), ls, le)
in
    if span.start >= 0 then
        quote_prefix_in(d, span.start, span.finish)
    else
        0
end

(* Before any layout there is no row to stand on: the caret sits at the
   column origin of its line. *)
fun caret_xy{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    scroll: int,
    lh: PxSumNat,
    scratch: &Buf >> _,
    x: &int >> _,
    y: &int >> _
): void =
    if visual_layout_refresh(f, r, d) then let
        val point = visual_caret_point(f, d, colx, oy, scroll, lh, scratch)
        val () = x := point.x
    in
        y := point.y
    end else let
        val () = x := colx
    in
        y := isub(iadd(oy, doc_line_y(d, doc_line_of(d, doc_caret(d)))), scroll)
    end
