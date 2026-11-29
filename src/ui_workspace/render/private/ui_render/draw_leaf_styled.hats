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
    lh: int,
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
        else
            draw_leaf_content(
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
                pen_line,
                is_read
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
    lh: int,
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
    lh: int,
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
    lh: int,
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
    viewmode: ViewMode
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
        rend_rect(r, colx, iadd(y, 4), editor_colw(f, r, ox, pw), 2, col_line())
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
            editor_colw(f, r, ox, pw),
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
        draw_node_mathb(f, r, d, i, colx, y, lh, editor_colw(f, r, ox, pw), pen_x, pen_line)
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
        draw_container_box(r, d, i, k, colx, y, h, lh, editor_colw(f, r, ox, pw), iw)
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
    lh: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    hovy: int
): void = let
    val k = doc_node_kind_at(d, i)
    val y = isub(iadd(oy, doc_node_y_at(d, i)), scroll)
    val h = doc_node_height_at(d, i)
    val colx = editor_colx(f, r, ox, pw)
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
            viewmode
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
    lh: int,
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
    hovy: int
): void =
    if i < nn then let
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
                hovy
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
                hovy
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
    lh: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    i: int,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    hovy: int
): void = let
    val si = airlock_int(i)
    val sn = doc_node_count(d)
in
    if si >= 0 then (
        if si <= sn then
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
                si,
                sn,
                py,
                pa,
                pen_x,
                pen_line,
                viewmode,
                hovy
            )
        else
            ()
    ) else
        ()
end

implement line_quote_prefix(d, ls, le) = let
    val p = skip_spaces(d, ls, le)
in
    if ilt(p, le) andalso doc_byte_is(d, p, CHAR_GT) then let
        val next_p = (
            if ilt(iadd(p, 1), le) andalso doc_byte_is(d, iadd(p, 1), CHAR_SPACE) then
                iadd(p, 2)
            else
                iadd(p, 1)
        )
        val quoted = airlock_int(isub(next_p, ls))
    in
        if quoted >= 0 then
            quoted
        else let
            val () = println!(
                "event=quote_prefix status=rejected reason=negative_length length=",
                quoted
            )
        in
            0
        end
    end else
        0
end

fun row_quote_prefix{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rst: int): int = let
    val line = doc_line_of(d, rst)
    val ls = doc_line_start(d, line)
    val le =
        if ilt(iadd(line, 1), doc_nlines(d)) then
            doc_line_start(d, iadd(line, 1))
        else
            doc_text_len(d)
in
    if ieq(rst, ls) then
        line_quote_prefix(d, ls, le)
    else
        0
end

fun caret_calc_pos{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    caret: int,
    row: &int >> _
): @(int, int, int) = let
    val line = doc_line_of(d, caret)
    val ls = doc_line_start(d, line)
    val le =
        if ilt(iadd(line, 1), doc_nlines(d)) then
            doc_line_start(d, iadd(line, 1))
        else
            doc_text_len(d)
    val wc = doc_get_wrap(d)
    val off_cps = doc_codepoints(d, ls, caret)
    val rw = (if wc > 0 then idiv(off_cps, wc) else 0): int
    val () = row := rw
    val rst = (
        if wc > 0 then
            doc_advance_cps(d, ls, le, imul(rw, wc))
        else
            ls
    ): int
    val ren = (
        if wc > 0 then
            doc_advance_cps(d, rst, le, wc)
        else
            le
    ): int
    val p_rst = iadd(rst, row_quote_prefix(d, rst))
in
    @(line, p_rst, imax(p_rst, ren))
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
    lh: int,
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

fun draw_sel_rect(r: !Rend, wa: int, wb: int, colx: int, sy: int, lh: int): void = let
    val xmin = imin(wa, wb)
    val xmax = imax(wa, wb)
    val sx = iadd(colx, xmin)
    val sw = imax(isub(xmax, xmin), 4)
in
    rend_rect(r, sx, sy, sw, lh, col_sel())
end

fun draw_sel_row_col{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rst: int,
    ren: int,
    a: int,
    b: int,
    colx: int,
    sy: int,
    lh: int,
    c: uint,
    scratch: &Buf >> _
): void = let
    val pfx = row_quote_prefix(d, rst)
    val p_rst = iadd(rst, pfx)
    val p_ren = imax(p_rst, ren)
    val sa = imax(p_rst, a)
    val sb = imin(p_ren, b)
in
    if ilt(sa, sb) then let
        val base_x = row_base_pos(f, r, d, p_rst, p_ren, colx, scratch)
        val scap = buf_cap(scratch)
        val rlen = doc_slice_buf(d, p_rst, p_ren, scratch, scap)
        val at_eol = (if ige(b, p_ren) then 1 else 0): int
        var rel_sx: int = 0
        var rel_sw: int = 0
        val () = line_selection_span(
            f,
            r,
            scratch,
            rlen,
            isub(sa, p_rst),
            isub(sb, p_rst),
            at_eol,
            rel_sx,
            rel_sw
        )
        val sx = iadd(base_x, rel_sx)
        val sw = rel_sw
    in
        rend_rect(r, sx, sy, sw, lh, c)
    end else
        ()
end

fun draw_sel_rows_col_m{nD1,tD1:nat}{i,n:int | i <= n} .<n-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ls: int,
    le: int,
    a: int,
    b: int,
    colx: int,
    base_sy: int,
    lh: int,
    wc: int,
    row: int(i),
    rows: int(n),
    c: uint,
    scratch: &Buf >> _
): void =
    if row < rows then let
        val rst = (
            if wc > 0 then
                doc_advance_cps(d, ls, le, imul(row, wc))
            else
                ls
        ): int
        val ren = (
            if wc > 0 then
                doc_advance_cps(d, rst, le, wc)
            else
                le
        ): int
        val sy = iadd(base_sy, imul(row, lh))
        val () = draw_sel_row_col(f, r, d, rst, ren, a, b, colx, sy, lh, c, scratch)
    in
        draw_sel_rows_col_m(f, r, d, ls, le, a, b, colx, base_sy, lh, wc, row + 1, rows, c, scratch)
    end else
        ()

fun draw_sel_rows_col{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ls: int,
    le: int,
    a: int,
    b: int,
    colx: int,
    base_sy: int,
    lh: int,
    wc: int,
    rows: int,
    c: uint,
    scratch: &Buf >> _
): void = let
    val sr = airlock_int(rows)
in
    if sr >= 0 then
        draw_sel_rows_col_m(f, r, d, ls, le, a, b, colx, base_sy, lh, wc, 0, sr, c, scratch)
    else
        ()
end

fun draw_sel_line_col{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ls: int,
    le: int,
    smin: int,
    smax: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    c: uint,
    scratch: &Buf >> _
): void = let
    val a = imax(ls, smin)
    val b = imin(le, smax)
in
    if ilt(a, b) then let
        val line = doc_line_of(d, ls)
        val sy = isub(iadd(oy, doc_line_y(d, line)), scroll)
        val wc = doc_get_wrap(d)
        val cols = doc_codepoints(d, ls, le)
        val rows = (
            if wc > 0 andalso igt(cols, wc) then
                idiv(iadd(cols, isub(wc, 1)), wc)
            else
                1
        ): int
    in
        if rows <= 1 then
            draw_sel_row_col(f, r, d, ls, le, a, b, colx, sy, lh, c, scratch)
        else
            draw_sel_rows_col(f, r, d, ls, le, a, b, colx, sy, lh, wc, rows, c, scratch)
    end else
        ()
end

fun draw_sel_line{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ls: int,
    le: int,
    smin: int,
    smax: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): void = draw_sel_line_col(f, r, d, ls, le, smin, smax, colx, oy, scroll, lh, col_sel(), scratch)
