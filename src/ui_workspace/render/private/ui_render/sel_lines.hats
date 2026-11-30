staload "data_font/text/font_text_draw.sats"

fun sel_lines_m{nD1,tD1:nat}{i,n:int | i <= n} .<n-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    li: int(i),
    nl: int(n),
    l1: int,
    smin: int,
    smax: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): void =
    if li < nl then (
        if ile(li, l1) then let
            val ls = doc_line_start(d, li)
            val le =
                if ilt(iadd(li, 1), nl) then
                    doc_line_start(d, iadd(li, 1))
                else
                    doc_text_len(d)
            val () = draw_sel_line(f, r, d, ls, le, smin, smax, colx, oy, scroll, lh, scratch)
        in
            sel_lines_m(f, r, d, li + 1, nl, l1, smin, smax, colx, oy, scroll, lh, scratch)
        end else
            ()
    ) else
        ()

fun draw_sel_lines{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    l0: int,
    l1: int,
    smin: int,
    smax: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): void = let
    val sl = airlock_int(l0)
    val nl = airlock_int(doc_nlines(d))
in
    if sl <= nl then
        sel_lines_m(f, r, d, sl, nl, l1, smin, smax, colx, oy, scroll, lh, scratch)
    else
        ()
end

fun draw_selection{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): void =
    if visual_layout_refresh(f, r, d) then
        visual_draw_selection(f, r, d, colx, oy, scroll, lh, scratch)
    else
        ()

fun draw_caret{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): void = let
    var cx: int = 0
    var cy: int = 0
    val () = caret_xy(f, r, d, colx, oy, scroll, lh, scratch, cx, cy)
    val bar = if igt(lh, 0) then lh else 1
    val () = rend_rect(r, cx, cy, 2, bar, col_caret())
in
end

fun find_first_vis_m{nD1,tD1:nat}{l:nat}{h:int | l <= h; h <= nD1} .<h-l>. (
    d: !DocOf(nD1, tD1),
    lo: int(l),
    hi: int(h),
    target_y: int
): int =
    if lo < hi then let
        val mid = bsearch_mid_lt(lo, hi)
        val y = doc_node_y_at(d, mid)
        val h = doc_node_height_at(d, mid)
        val known = doc_visual_node_bottom(d, mid)
        val bottom = if known.found then known.value else iadd(y, h)
    in
        if ilt(bottom, target_y) then
            find_first_vis_m(d, mid + 1, hi, target_y)
        else
            find_first_vis_m(d, lo, mid, target_y)
    end else
        lo

fun find_first_vis{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lo: int, hi: int, target_y: int): int = let
    val sl = airlock_int(lo)
    val sh = airlock_int(hi)
    val count = doc_node_count(d)
in
    if sl >= 0 then (
        if sl <= sh then (
            if sh <= count then
                find_first_vis_m(d, sl, sh, target_y)
            else
                lo
        ) else
            lo
    ) else
        lo
end

fun rewind_line_start_m{nD1,tD1:nat}{i:nat | i <= nD1} .<i>. (
    d: !DocOf(nD1, tD1),
    idx: int(i),
    target_line: int
): int =
    if idx <= 0 then
        0
    else let
        val prev = idx - 1
        val pline = doc_line_of(d, doc_node_start_at(d, prev))
    in
        if ieq(pline, target_line) then
            rewind_line_start_m(d, prev, target_line)
        else
            idx
    end

fun rewind_line_start{nD1,tD1:nat}(d: !DocOf(nD1, tD1), idx: int, target_line: int): int = let
    val si = airlock_int(idx)
    val count = doc_node_count(d)
in
    if si >= 0 then (
        if si <= count then
            rewind_line_start_m(d, si, target_line)
        else
            0
    ) else
        0
end

implement first_vis_node(d, scroll) = let
    val n = doc_nnodes(d)
in
    if ile(n, 0) then
        0
    else if ile(scroll, 0) then
        0
    else let
        val raw_idx = find_first_vis(d, 0, n, scroll)
    in
        if ige(raw_idx, n) then
            raw_idx
        else let

        in
            case+ node_ix(doc_node_count(d), raw_idx) of
            | @{found = true, at = x} =>
                rewind_line_start(d, raw_idx, doc_line_of(d, doc_node_start_at(d, x)))
            | @{found = false, at = _} => raw_idx
        end
    end
end

fun draw_flash_word_fallback{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    fl: int,
    f_st: int,
    f_en: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    col: uint,
    scratch: &Buf >> _
): void = let
    val ls = doc_line_start(d, fl)
    val le =
        if ilt(iadd(fl, 1), doc_nlines(d)) then
            doc_line_start(d, iadd(fl, 1))
        else
            doc_text_len(d)
in
    draw_sel_line_col(f, r, d, ls, le, f_st, f_en, colx, oy, scroll, lh, col, scratch)
end

fun draw_flash_line{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    oy: int,
    scroll: int,
    lh: int,
    ox: int,
    colx: int,
    pw: int,
    ph: int,
    scratch: &Buf >> _,
    now: Instant
): void = let
    var f_st: int = 0
    var f_en: int = 0
    val fl = doc_get_flash_span(d, now, f_st, f_en)
in
    if ige(fl, 0) andalso ilt(fl, doc_nlines(d)) then let
        val fy = isub(iadd(oy, doc_line_y(d, fl)), scroll)
        val fh = imax(lh, doc_line_step(d, fl))
        val () = rend_rect(r, colx, fy, editor_colw(f, r, ox, pw), fh, col_flash_line())
        val wcol = col_flash_word()
    in
        if igt(f_en, f_st) then (
            if visual_layout_refresh(f, r, d) then
                visual_draw_band(f, r, d, f_st, f_en, colx, oy, scroll, lh, ph, 0, 0, wcol, scratch)
            else
                ()
        ) else
            ()
    end else
        ()
end

fun draw_doc_content{nD1,tD1:nat}(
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
    viewmode: ViewMode,
    colx: int,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    hovy: int
): void = let
    val () = draw_flash_line(f, r, d, oy, scroll, lh, ox, colx, pw, ph, scratch, cache_frame_now(c))
in
    if doc_nnodes(d) > 0 then let
        val start_i = first_vis_node(d, scroll)
    in
        draw_nodes_impl(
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
            start_i,
            py,
            pa,
            pen_x,
            pen_line,
            viewmode,
            hovy
        )
    end else if visual_layout_refresh(f, r, d) then
        (* the drawn width is not needed here *)
        seen_int(visual_draw_slice(
            f,
            r,
            d,
            0,
            doc_text_len(d),
            colx,
            oy,
            scroll,
            lh,
            ph,
            col_text(),
            scratch
        ))
    else
        ()
end

fun draw_gutter_num(
    f: !Font,
    r: !Rend,
    line: int,
    colx: int,
    yy: int,
    scratch: &Buf >> _
): void = let
    val () = buffer_clear(scratch)
    val () = buffer_append_integer(scratch, iadd(line, 1))
    val slen = buf_len(scratch)
    val tw = font_width_buf(f, r, scratch, slen)
    val num_end = gutter_num_end_x(f, r, colx)
    val tx = isub(num_end, tw)
in
    (* the drawn width is not needed here *)
    seen_int(font_draw_buf(f, r, tx, yy, scratch, slen, col_gutter()))
end

fun draw_gutter_line{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    line: int,
    colx: int,
    oy: int,
    scroll: int,
    ph: int,
    scratch: &Buf >> _
): void = let
    val step = doc_line_step(d, line)
in
    if step > 0 then let
        val yy = isub(iadd(oy, doc_line_y(d, line)), scroll)
    in
        if ilt(yy, isub(oy, step)) orelse igt(yy, iadd(oy, ph)) then
            ()
        else
            draw_gutter_num(f, r, line, colx, yy, scratch)
    end else
        ()
end

fun draw_gutter_range_m{nD1,tD1:nat}{i,n:int | i <= n} .<n-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    li: int(i),
    en: int(n),
    colx: int,
    oy: int,
    scroll: int,
    ph: int,
    scratch: &Buf >> _
): void =
    if li < en then let
        val () = draw_gutter_line(f, r, d, li, colx, oy, scroll, ph, scratch)
    in
        draw_gutter_range_m(f, r, d, li + 1, en, colx, oy, scroll, ph, scratch)
    end else
        ()

fun draw_gutter_range{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    li: int,
    en: int,
    colx: int,
    oy: int,
    scroll: int,
    ph: int,
    scratch: &Buf >> _
): void = let
    val sl = airlock_int(li)
    val se = airlock_int(en)
in
    if sl <= se then
        draw_gutter_range_m(f, r, d, sl, se, colx, oy, scroll, ph, scratch)
    else
        ()
end

fun draw_line_gutter{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): void = let
    val n = doc_nlines(d)
    (* clamp: the line before the first visible one does not exist when the view is within one line of the document top *)
    val start_li = imax(0, isub(line_at_y_fast(d, scroll, lh), 1))
    val end_li = imin(n, iadd(line_at_y_fast(d, iadd(scroll, ph), lh), 2))
in
    draw_gutter_range(f, r, d, start_li, end_li, colx, oy, scroll, ph, scratch)
end

fun draw_document_prepared_ex{nD1,tD1:nat}(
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
    viewmode: ViewMode,
    height: int,
    colx: int,
    shover: Toggle,
    sdrag: Toggle,
    hovy: int
): void = let
    var py: int = oy
    var pa: int = 0
    var pen_x: int = colx
    var pen_line: int = ~1
    val () = rend_clip_push(r, ox, oy, pw, ph)
    val () = draw_line_gutter(f, r, d, colx, oy, pw, ph, scroll, lh, scratch)
    val show_active = is_view_edit(viewmode) andalso doc_cursor_active(d)
    val show_sel = is_view_read(viewmode) orelse doc_cursor_active(d)
    val () =
        if show_sel then
            draw_selection(f, r, d, colx, oy, scroll, lh, scratch)
        else
            ()
    val () = draw_doc_content(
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
        viewmode,
        colx,
        py,
        pa,
        pen_x,
        pen_line,
        hovy
    )
    val () =
        if show_active then
            draw_caret(f, r, d, colx, oy, scroll, lh, scratch)
        else
            ()
    val () = rend_clip_pop(r)
    val () =
        if igt(height, ph) then
            ui_scroll_bar(
                r,
                isub(iadd(ox, pw), 8),
                oy,
                8,
                ph,
                Vertical,
                height,
                ph,
                scroll,
                shover,
                sdrag
            )
        else
            ()
    val () = (* the last pen position after the final node is not needed *) seen_int(py)
    val () = seen_int(pa)
in
end

fun draw_document_scrolled_ex{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh0: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    shover: Toggle,
    sdrag: Toggle,
    hovy: int,
    out_h: &int >> _
): int = let
    val lh =
        if font_text_active(f) then
            font_document_line_height(f, lh0)
        else
            lh0
    val colx = editor_colx(f, r, ox, pw)
    val width = editor_colw(f, r, ox, pw)
    val state = work_state(c)
    val line =
        if doc_layout_cache_height(d) > 0 then
            line_at_y_fast(d, scroll, lh)
        else
            ~1
    val scope: EmbedWorkScope = @{
        active = state.enabled,
        document = doc_identity(d),
        anchorLine = line,
        scroll = isub(scroll, if ilt(line, 0) then 0 else doc_line_y(d, line)),
        height = ph,
        foreground = true,
        childDelta = 0,
        band = EmbedWorkVisible()
    }
    val () = work_set_scope(c, scope)
    val raw_height = prepare_document_layout(f, d, c, r, vault, lh, width, mode)
    (* clamp: a document shorter than one line has no scroll range *)
    val max_scroll = imax(0, isub(raw_height, lh))
    val anchored =
        if state.enabled then
            (* clamp: a scroll above the top (overscroll, or a deferred layout anchored above line 0) pins the view at 0 *)
            imin(max_scroll, imax(0, work_top(d, scope)))
        else
            (* clamp: a scroll above the top (overscroll, or a deferred layout anchored above line 0) pins the view at 0 *)
            imin(max_scroll, imax(0, scroll))
    val view = follow_view(
        f,
        r,
        d,
        c,
        vault,
        lh,
        width,
        mode,
        ph,
        scope,
        @{top = anchored, height = raw_height}
    )
    val adjusted = view.top
    (* clamp: a pane shorter than one line leaves no bottom padding *)
    val total_height = iadd(view.height, imax(0, isub(ph, lh)))
    val () = out_h := total_height
    val () = draw_document_prepared_ex(
        f,
        r,
        d,
        ox,
        oy,
        pw,
        ph,
        adjusted,
        lh,
        vault,
        c,
        scratch,
        mode,
        total_height,
        colx,
        shover,
        sdrag,
        hovy
    )
    val () = work_set_scope(c, state.scope)
in
    adjusted
end

fun draw_document_scrolled{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh0: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode
): int = let
    var dummy_h: int = 0
in
    draw_document_scrolled_ex(
        f,
        r,
        d,
        ox,
        oy,
        pw,
        ph,
        scroll,
        lh0,
        vault,
        c,
        scratch,
        mode,
        Off,
        Off,
        ~1,
        dummy_h
    )
end

implement draw_doc(f, r, d, ox, oy, pw, ph, scroll, lh, vault, c, scratch, mode) =
    (* the drawn width is not needed here *)
    seen_int(draw_document_scrolled(f, r, d, ox, oy, pw, ph, scroll, lh, vault, c, scratch, mode))

fun draw_tab_bg_and_sep(
    r: !Rend,
    bx: int,
    tab_w: int,
    tb_h: int,
    is_act: bool,
    is_hov: bool,
    show_left_sep: bool
): void =
    if is_act then let
        val () = rend_rrect_ex(
            r,
            bx,
            4,
            tab_w,
            isub(tb_h, 4),
            8,
            8,
            0,
            0,
            col_bg(),
            col_bg(),
            1,
            col_line(),
            1
        )
    in
        rend_rect(r, iadd(bx, 1), isub(tb_h, 1), isub(tab_w, 2), 1, col_bg())
    end else if is_hov then
        rend_rrect(
            r,
            iadd(bx, 2),
            6,
            imax(1, isub(tab_w, 4)),
            imax(1, isub(tb_h, 12)),
            6,
            col_tab_hover()
        )
    else if show_left_sep then
        rend_rect(r, bx, idiv(isub(tb_h, 16), 2), 1, 16, col_line())
    else
        ()

fun draw_tab_close_btn(
    f: !Font,
    r: !Rend,
    bx: int,
    tab_w: int,
    tb_h: int,
    hx: int,
    hy: int,
    show_close: bool
): void =
    if not(show_close) then
        ()
    else let
        val pill_x = isub(iadd(bx, tab_w), 22)
        val pill_y = idiv(isub(tb_h, 18), 2)
        val over_x =
            ige(hx, isub(iadd(bx, tab_w), 24))
                andalso ilt(hx, iadd(bx, tab_w))
                andalso ige(hy, 0)
                andalso ilt(hy, tb_h)
        val () =
            if over_x then
                rend_rrect(r, pill_x, pill_y, 18, 18, 5, col_surface_hi())
            else
                ()
        val xcol = if over_x then col_heading() else col_muted()
    in
        ui_draw_icon(
            f,
            r,
            UI_ICON_CLOSE,
            isub(iadd(bx, tab_w), 17),
            idiv(isub(tb_h, 8), 2),
            8,
            xcol
        )
    end

fun tab_is_hovered(bx: int, tab_w: int, tb_h: int, hx: int, hy: int): bool =
    ige(hx, bx) andalso ilt(hx, iadd(bx, tab_w)) andalso ige(hy, 0) andalso ilt(hy, tb_h)

fun draw_tab_frame_hover(
    f: !Font,
    r: !Rend,
    title: !Buf,
    bx: int,
    tab_w: int,
    i: int,
    active: int,
    hx: int,
    hy: int,
    show_left_sep: bool
): void = let
    val lh = font_line_h(f)
    val tb_h = chrome_topbar_h(lh)
    val is_act = ieq(i, active)
    val is_hov = tab_is_hovered(bx, tab_w, tb_h, hx, hy)
    val () = draw_tab_bg_and_sep(r, bx, tab_w, tb_h, is_act, is_hov, show_left_sep)
    val pad_r = if is_hov then 26 else 8
    val tcol =
        if is_act then
            col_white()
        else if is_hov then
            col_heading()
        else
            col_muted()
    val () = ui_draw_fitted_buf(f, r, bx, 4, tab_w, isub(tb_h, 8), 8, pad_r, Off, title, tcol)
in
    draw_tab_close_btn(f, r, bx, tab_w, tb_h, hx, hy, is_hov)
end

fun draw_tab_frame(
    f: !Font,
    r: !Rend,
    title: !Buf,
    bx: int,
    tab_w: int,
    i: int,
    active: int
): void = draw_tab_frame_hover(f, r, title, bx, tab_w, i, active, ~1, ~1, false)

fun tab_pane_match(filter: int, tab_pane: !Buf, i: int): bool =
    if filter < 0 then
        true
    else if i < buf_len(tab_pane) then
        buf_byte_is(tab_pane, i, filter)
    else
        ieq(0, filter)

fun count_pane_tabs{n:nat} .<n>. (
    ts: !TabList(n),
    i: int,
    filter: int,
    tab_pane: !Buf,
    acc: int
): int =
    case+ ts of
    | TNil() => acc
    | TCons(_, _, _, _, rest) => let
            val next_acc =
                if tab_pane_match(filter, tab_pane, i) then
                    iadd(acc, 1)
                else
                    acc
        in
            count_pane_tabs(rest, iadd(i, 1), filter, tab_pane, next_acc)
        end

implement tab_box_width_for_bar(avail_w, pane_tabs) =
    if ile(avail_w, 0) orelse ile(pane_tabs, 0) then
        UI_TAB_FIXED_WIDTH
    else let
        val w = airlock_int(imin(UI_TAB_FIXED_WIDTH, imax(44, idiv(avail_w, pane_tabs))))
    in
        if w >= 0 then
            w
        else let
            val () = println!("event=tab_box_width status=rejected reason=negative_width width=", w)
        in
            UI_TAB_FIXED_WIDTH
        end
    end
