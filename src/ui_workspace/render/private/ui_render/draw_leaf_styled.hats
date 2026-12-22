staload "data_font/text/font_text_draw.sats"

(* The text of an escape starts after its backslash; a node that starts outside the text keeps
   its start. *)
fn escape_text_start{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: I32):<!ntm> I32 =
    case+ text_ix(doc_text_len(d), st) of
    | @{found = false, at = _} => st
    | @{found = true, at = q} => let
            prval () = doc_bounds(d)
        in
            q + 1
        end

fn draw_leaf_styled{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    view: ReadView,
    scratch: &Buf >> _,
    pen_x: &PenPos >> _,
    pen_line: &int >> _,
    viewmode: ViewMode
):<1> void = let
    val flags = doc_node_flags_at(d, i)
    val st0 = doc_node_start_at(d, i)
    val is_read =
        doc_line_is_preview(d, if is_view_read(viewmode) then On else Off, doc_line_of(d, st0))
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
                escape_text_start(d, st0)
            else
                st0
        ): I32
        val en = doc_node_end_at(d, i)
        val p_k = parent_kind(d, i)
    in
        if is_read andalso is_kind(k, KTask) then
            draw_task_box(
                f,
                r,
                d,
                st,
                en,
                task_status(d, i),
                view.y,
                view.scroll,
                view.lh,
                view.column.x,
                scratch
            )
        else if is_read andalso is_kind(p_k, KMath) then
            draw_leaf_math_inline(f, r, d, i, view, st0, en, scratch, pen_x, pen_line)
        else
            draw_leaf(
                if is_read then LeafRead() else LeafPlain(),
                f,
                r,
                d,
                i,
                k,
                view,
                st,
                en,
                scratch,
                pen_x,
                pen_line
            )
    end
end

(* The width of two spaces: the indent a nested quote or callout is drawn at. *)
fn indent_width(f: !Font, r: !Rend, scratch: &Buf >> _):<1> PxNat = let
    val () = buffer_clear(scratch)
    val () = buffer_append_string(scratch, "  ")
    val slen = buf_len(scratch)
in
    font_width_buf(f, r, scratch, slen)
end

fn draw_container_box{nD1,tD1:nat}{ix:nat | ix < nD1}(
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    colx: TextX,
    y: int,
    h: int,
    lh: PxSumNat,
    colw: PxNat,
    iw: PxNat
):<1> void =
    if is_kind(k, KQuote) then let
        val x0 = colx - 8 + container_indent(d, i, iw)
    in
        rend_rect(r, x0, y, 3, max(h, lh), col_quote())
    end else if is_kind(k, KCallout) then let
        val x0 = colx - 8 + container_indent(d, i, iw)
        val hh = max(h, lh)
        (* clamp: in a narrow pane a deeply nested callout starts past the column end and has no width *)
        val () = rend_rect(r, x0, y, max(0, colx + colw - x0), hh, callout_tint(d, i))
    in
        rend_rect(r, x0, y, 3, hh, callout_color(d, i))
    end else if is_kind(k, KFm) then
        rend_rect(r, colx, y, colw, max(h, lh), col_surface())
    else if not(is_kind(k, KCode) orelse is_kind(k, KMathBlock)) then
        ()
    else let
        val fl = doc_node_flags_at(d, i)
        val () = rend_rect(r, colx, y, colw, max(h, lh), col_codebg())
    in
        if iand(fl, FL_ERROR) != 0 then
            rend_rect(r, colx, y, 3, max(h, lh), col_danger())
        else
            ()
    end

fn draw_raw_block_prefix{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    view: ReadView,
    scratch: &Buf >> _
):<1> void =
    if is_kind(k, KQuote) then let
        val st = doc_node_start_at(d, i)
        val cs = doc_node_cstart_at(d, i)
    in
        if ige(st, 0) andalso igt(cs, st) then
            (* the drawn width is not needed here *)
            seen_int(draw_view_slice(f, r, d, st, cs, view, col_muted(), scratch))
        else
            ()
    end else let
        val p_k = parent_kind(d, i)
    in
        if not(is_kind(p_k, KCallout)) then
            ()
        else let
            val st = doc_node_start_at(d, i)
            val ls = doc_line_start(d, doc_line_of(d, st))
        in
            if ige(ls, 0) andalso igt(st, ls) then
                (* the drawn width is not needed here *)
                seen_int(draw_view_slice(f, r, d, ls, st, view, col_muted(), scratch))
            else
                ()
        end
    end

fn draw_node_content{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    view: ReadView,
    y: WindowY,
    h: WindowH,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &PenPos >> _,
    pen_line: &int >> _,
    viewmode: ViewMode
):<1> void = let
    val line = doc_line_of(d, doc_node_start_at(d, i))
    val prev_line = doc_line_is_preview(d, if is_view_read(viewmode) then On else Off, line)
    val () =
        if not(prev_line) then
            draw_raw_block_prefix(f, r, d, i, k, view, scratch)
        else
            ()
in
    if is_heading(k) then (
        pen_x := pen_of(view.column.x);
        draw_node_heading(d, i, y, py, pa)
    ) else if is_kind(k, KHr) andalso prev_line then (
        pen_x := pen_of(view.column.x);
        rend_rect(r, view.column.x, y + 4, view.column.w, 2, col_line())
    ) else if is_kind(k, KTableDelim) andalso prev_line then (
        pen_x := pen_of(view.column.x);
        (* the drawn width is not needed here *)
        seen_int(draw_view_slice(
            f,
            r,
            d,
            doc_node_start_at(d, i),
            doc_node_end_at(d, i),
            view,
            col_line(),
            scratch
        ))
    ) else if is_kind(k, KImage) andalso prev_line then (
        pen_x := pen_of(view.column.x);
        draw_node_image(f, r, d, i, view.column.w, view.column.x, y, h, vault, c)
    ) else if is_kind(k, KEmbed) andalso prev_line then (
        pen_x := pen_of(view.column.x);
        draw_node_embed(f, r, d, i, view, y, h, vault, c, scratch)
    ) else if is_kind(k, KMathb) andalso prev_line then (
        pen_x := pen_of(view.column.x);
        draw_node_mathb(f, r, d, i, view.column.x, y, view.lh, view.column.w)
    ) else if kind_is_leaf(k) then
        draw_leaf_styled(f, r, d, i, k, view, scratch, pen_x, pen_line, viewmode)
    else let
        val iw = (
            if is_kind(k, KQuote) orelse is_kind(k, KCallout) then
                indent_width(f, r, scratch)
            else
                0
        ): PxNat
    in
        draw_container_box(r, d, i, k, view.column.x, y, h, view.lh, view.column.w, iw)
    end
end

fn draw_node{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    view: ReadView,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &PenPos >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    hovy: int
):<1> void = let
    val k = doc_node_kind_at(d, i)
    val y = docpx_window(view.y, doc_node_top_at(d, i), view.scroll)
    val h = docpx_height(doc_node_extent_at(d, i))
    val p_k = parent_kind(d, i)
    val in_read = doc_line_is_preview(
        d,
        if is_view_read(viewmode) then On else Off,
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
        val () = draw_arrow(f, r, d, i, view.column.x, y, max(view.lh, h), hovy, viewmode)
    in
        draw_node_content(
            f,
            r,
            d,
            i,
            k,
            view,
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
    view: ReadView,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    i: int(i),
    nn: int(nD1),
    py: &int >> _,
    pa: &int >> _,
    pen_x: &PenPos >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    hovy: int
):<1> void =
    if i < nn then let
        prval () = doc_bounds(d)
        val bottom = view.scroll + llint_of_any_int(view.h) + 64LL
    in
        if doc_node_top_at(d, i) > bottom then
            ()
        else let
            val () = draw_node(
                f,
                r,
                d,
                i,
                view,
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
                view,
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

fn draw_nodes_impl{nD1,tD1:nat}{i:int}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: ReadView,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    i: int(i),
    py: &int >> _,
    pa: &int >> _,
    pen_x: &PenPos >> _,
    pen_line: &int >> _,
    viewmode: ViewMode,
    hovy: int
):<1> void = let
    val sn = doc_node_count(d)
    (* the first node drawn is parsed once against the node table (span_in) *)
    val from = span_in(sn, i, sn)
in
    if from.start >= 0 then
        draw_nodes_m(
            f,
            r,
            d,
            view,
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
            hovy
        )
    else
        ()
end

(* The width of the "> " prefix of the line [s, e) of the text: past the leading spaces, a ">"
   and the one space after it. *)
fn quote_prefix_in{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    s: int(s),
    e: int(e)
):<1> [w:nat] int(w) = let
    prval () = doc_bounds(d)
    val [p:int] p = skip_spaces_m(d, s, e)
in
    if p >= e then
        0
    else if doc_byte_at(d, p) <> CHAR_GT then
        0
    else if p + 1 >= e then
        p + 1 - s
    else if doc_byte_at(d, p + 1) = CHAR_SPACE then
        p + 2 - s
    else
        p + 1 - s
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
fn caret_xy{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    scratch: &Buf >> _,
    x: &int >> _,
    y: &int >> _
):<1> void =
    if visual_layout_refresh(f, r, d) then let
        val point = visual_caret_point(f, d, colx, oy, scroll, lh, scratch)
        val () = x := point.x
    in
        y := point.y
    end else let
        val () = x := colx
    in
        y := docpx_window(oy, doc_line_top(d, doc_line_of(d, doc_caret(d))), scroll)
    end
