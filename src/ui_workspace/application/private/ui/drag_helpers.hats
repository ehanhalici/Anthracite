staload "data_font/text/font_text_draw.sats"

fun draw_drop_target(
    f: !Font,
    r: !Rend,
    x: PxSum,
    y: PxSum,
    w: PxSum,
    h: PxSum,
    text: string
): void = let
    val () = rend_rect(r, x, y, w, h, col_side())
    val () = ui_draw_border(
        r,
        arith_add(x, 4),
        arith_add(y, 4),
        arith_sub(w, 8),
        arith_sub(h, 8),
        2,
        col_accent()
    )
    val bw = 160
    val bh = 28
    val cx = arith_add(x, px_half(arith_sub(w, bw)))
    val cy = arith_add(y, px_half(arith_sub(h, bh)))
    val () = ui_badge(f, r, cx, cy, text, col_bg(), col_accent())
in
end

(* A vertical scroll bar's data: where its track starts, how long it is, the extent it scrolls
   (total, pixels of a document or rows) and the part of it one page shows (vis). Each surface
   builds its own; the thumb's length and place are ui_scroll_bar's (scroll_thumb). *)
typedef ScrollTrack(t:int) = @{
    top = WindowY,
    track_h = UiLen,
    total = llint(t),
    vis = int
}

(* The track of a document (its height in pixels) and that of a list or a window (an int). *)
typedef DocTrack = [t:nat | t <= DOC_PX_MAX + DOC_PX_MAX] ScrollTrack(t)
typedef ListTrack = [t:int | I32_MIN <= t; t <= I32_MAX] ScrollTrack(t)

(* Whether a press landed on the thumb (the scroll stays) or beside it (the thumb comes to the
   pointer: the scroll is scrollbar_drag's with the press's grab). *)
datatype ScrollHit =
    | ScrollOnThumb
    | ScrollOffThumb

(* A press: where it landed and the grab offset to keep for the drag. *)
typedef ScrollPress = @{
    hit = ScrollHit,
    grab = int
}

(* The thumb on the track; a bar with nothing to scroll fills its track. *)
fun scrollbar_thumb{t:int | t <= DOC_PX_MAX + DOC_PX_MAX}(
    t: ScrollTrack(t),
    scroll: DocYD
): ScrollThumb(UI_PX_MAX) = let
    val vis = llint_of_any_int(t.vis)
in
    if ile(t.track_h, 0) then
        @{off = 0, len = t.track_h}
    else if vis <= 0LL then
        @{off = 0, len = t.track_h}
    else if t.total <= vis then
        @{off = 0, len = t.track_h}
    else
        scroll_thumb(t.track_h, t.total, vis, scroll)
end

(* The scroll a drag with the pointer at y and the grab kept leads to. *)
fun scrollbar_drag{t:int | t <= DOC_PX_MAX + DOC_PX_MAX}(
    t: ScrollTrack(t),
    y: int,
    grab: int
): [s:nat | s == 0 || s <= t] llint(s) = let
    val vis = llint_of_any_int(t.vis)
in
    if vis <= 0LL then
        0LL
    else if t.total <= vis then
        0LL
    else let
        val at = llint_of_any_int(y) - llint_of_any_int(t.top) - llint_of_any_int(grab)
    in
        scroll_at_thumb(t.track_h, t.total, vis, at)
    end
end

(* A press at y with the content at scroll: on the thumb it keeps the grab; beside it the thumb
   is centred on the pointer. *)
fun scrollbar_press{t:int | t <= DOC_PX_MAX + DOC_PX_MAX}(
    t: ScrollTrack(t),
    scroll: DocYD,
    y: DragPos
): ScrollPress = let
    val thumb = scrollbar_thumb(t, scroll)
    (* how far the press is below the track's top *)
    val inside = arith_sub(y, t.top)
in
    if inside < thumb.off then
        @{hit = ScrollOffThumb(), grab = px_half(thumb.len)}
    else if arith_sub(inside, thumb.off) < thumb.len then
        @{hit = ScrollOnThumb(), grab = arith_sub(inside, thumb.off)}
    else
        @{hit = ScrollOffThumb(), grab = px_half(thumb.len)}
end

(* The same in the rows or pixels of a list or a window, whose scroll is an int. *)
fun list_drag{t:int | t <= I32_MAX}(
    t: ScrollTrack(t),
    y: int,
    grab: int
): [s:nat | s == 0 || s <= t] int(s) = int_of_llint(scrollbar_drag(t, y, grab))

(* The pixels of a document one page shows, one at least (a pane shorter than its header). *)
fun doc_page(h: int): [p:pos | p <= I32_MAX] llint(p) = let
    val page = llint_of_any_int(h)
in
    if page > 1LL then page else 1LL
end

fun doc_pane_total_h(s: &App_record, pane: int): DocY =
    if ieq(pane, 1) then
        s.doc_h_right
    else
        s.doc_h_left

fun doc_pane_tab_idx(s: &App_record, pane: int): int =
    if ieq(pane, 1) andalso is_on(s.split) then
        s.righti
    else
        s.active

fun doc_scroll_track(s: &App_record, pane: int, h: PxSumPos): DocTrack = let
    val track_h = max(1, arith_sub(h, s.doc_top_y))
    val total = doc_pane_total_h(s, pane)
in
    @{top = s.doc_top_y, track_h = track_h, total = total, vis = track_h}
end

fun begin_doc_scroll_drag_tabs(
    s: &App_record >> _,
    ts: Tabs,
    pane: int,
    y: Px,
    h: PxSumPos
): Tabs = let
    val idx = doc_pane_tab_idx(s, pane)
    val track = doc_scroll_track(s, pane, h)
    val p = scrollbar_press(track, tabs_get_scroll(ts, tab_ix(idx)), y)
    val () = s.focus := toggle_of(ieq(pane, 1))
    val () = s.drag := DragDocScroll
    val () = s.scroll_drag_pane := pane
    val () = s.scroll_drag_grab_y := p.grab
in
    case+ p.hit of
    | ScrollOnThumb() => ts
    | ScrollOffThumb() => tabs_set_scroll(ts, tab_ix(idx), scrollbar_drag(track, y, p.grab))
end

fun motion_doc_scroll(s: &App_record >> _, y: int): void = let
    val pane = s.scroll_drag_pane
    val idx = doc_pane_tab_idx(s, pane)
    val nsc = scrollbar_drag(doc_scroll_track(s, pane, s.last_h), y, s.scroll_drag_grab_y)
    val ts = s.tabs;
    val () = s.tabs := TNil()
    val ts2 = tabs_set_scroll(ts, tab_ix(idx), nsc)
    val ph = s.tabs;
    val () = s.tabs := ts2
in
    tabs_free(ph)
end

(* The tree's bar: the thumb is sized by the rows a page shows, not by the track. *)
fun tree_scroll_track(
    s: &App_record,
    h: PxSumPos
): [t:nat | t <= TREE_ROWS_MAX] ScrollTrack(t) = let
    val top_y = tree_top_y_of(s)
    val total = llint_of_int(tree_visible_count(s))
in
    @{top = top_y, track_h = max(1, arith_sub(h, top_y)), total = total, vis = tree_page_rows(s, h)}
end

fun begin_tree_scroll_drag(s: &App_record >> _, y: DragPos, h: PxSumPos): void = let
    val track = tree_scroll_track(s, h)
    val p = scrollbar_press(track, llint_of_int(s.treescroll), y)
    val () = s.drag := DragTreeScroll
    val () = s.scroll_drag_grab_y := p.grab
in
    case+ p.hit of
    | ScrollOnThumb() => ()
    | ScrollOffThumb() => s.treescroll := list_drag(track, y, p.grab)
end

fun motion_tree_scroll(s: &App_record >> _, y: int): void =
    s.treescroll := list_drag(tree_scroll_track(s, s.last_h), y, s.scroll_drag_grab_y)

(* The results' bar: a press beside the thumb brings the thumb to the pointer, as the tree's. *)
fun search_scroll_track(s: &App_record): [t:nat | t <= SZ_MAX] ScrollTrack(t) = let
    val top_y = s.search_layout.resultsTop
    val total = llint_of_int(search_visible_count(s.hmeta, s.ixq))
in
    @{
        top = top_y,
        track_h = max(1, arith_sub(s.last_h, top_y)),
        total = total,
        vis = s.search_layout.rows
    }
end

fun motion_search_scroll(s: &App_record >> _, y: int): void =
    s.hscroll := list_drag(search_scroll_track(s), y, s.scroll_drag_grab_y)

fun begin_search_scroll_drag(s: &App_record >> _, y: DragPos): void = let
    val track = search_scroll_track(s)
    val p = scrollbar_press(track, llint_of_int(s.hscroll), y)
    val () = s.drag := DragSearchScroll
    val () = s.scroll_drag_grab_y := p.grab
in
    case+ p.hit of
    | ScrollOnThumb() => ()
    | ScrollOffThumb() => s.hscroll := list_drag(track, y, p.grab)
end

fun begin_editor_pan_tabs(s: &App_record >> _, ts: !Tabs, pane: int, y: int): void = let
    val idx = doc_pane_tab_idx(s, pane)
    val () = s.focus := toggle_of(ieq(pane, 1))
    val () = s.drag := DragEditorPan
    val () = s.scroll_drag_pane := pane
    val () = s.pan_start_y := y
in
    s.pan_start_scroll := tabs_get_scroll(ts, tab_ix(idx))
end

fun motion_editor_pan(s: &App_record >> _, y: int): void = let
    val pane = s.scroll_drag_pane
    val idx = doc_pane_tab_idx(s, pane)
    val total = doc_pane_total_h(s, pane)
    val most = total - doc_page(arith_sub(s.last_h, s.doc_top_y))
    val wanted = s.pan_start_scroll - (llint_of_any_int(y) - llint_of_any_int(s.pan_start_y))
    (* clamp: a pan past the top or the bottom of the document stops at the end; a document shorter
       than the pane has no scroll range *)
    val nsc = (
        if wanted <= 0LL then
            0LL
        else if most <= 0LL then
            0LL
        else if wanted < most then
            wanted
        else
            most
    ): DocYD
    val ts = s.tabs;
    val () = s.tabs := TNil()
    val ts2 = tabs_set_scroll(ts, tab_ix(idx), nsc)
    val ph = s.tabs;
    val () = s.tabs := ts2
in
    tabs_free(ph)
end

(* A one-line label in a box that floats over the window: the tab tooltip and the file and tab
   drag ghosts. The box is the label's width plus pad_w, at least min_w and (when capped) at most
   cap_w; an empty label counts as empty_w wide. It keeps margin pixels from the window's right
   edge and from the left, and is drawn with a shadow of the given radius; round corners take
   the same radius. *)
datatype ChipCorner =
      ChipRound
    | ChipSquare

datatype ChipCap =
      ChipCapped
    | ChipUncapped

typedef ChipLook = @{
    radius = UiPad,
    corner = ChipCorner,
    fill = uint,
    edge = uint,
    empty_w = PxNat,
    pad_w = PxNat,
    min_w = PxNat,
    cap = ChipCap,
    cap_w = PxNat,
    margin = PxNat,
    text_dx = UiPad,
    text_dy = UiPad
}

fun chip_look_tooltip(): ChipLook =
    @{
        radius = 6,
        corner = ChipRound(),
        fill = col_menu(),
        edge = col_line(),
        empty_w = 0,
        pad_w = 20,
        min_w = 80,
        cap = ChipUncapped(),
        cap_w = 0,
        margin = 8,
        text_dx = 10,
        text_dy = 5
    }

fun chip_look_file_drag(): ChipLook =
    @{
        radius = 6,
        corner = ChipRound(),
        fill = col_menu(),
        edge = col_accent(),
        empty_w = 0,
        pad_w = 16,
        min_w = 48,
        cap = ChipUncapped(),
        cap_w = 0,
        margin = 4,
        text_dx = 8,
        text_dy = 3
    }

fun chip_look_tab_drag(): ChipLook =
    @{
        radius = 4,
        corner = ChipSquare(),
        fill = col_menu(),
        edge = col_accent(),
        empty_w = 40,
        pad_w = 20,
        min_w = 64,
        cap = ChipCapped(),
        cap_w = UI_TAB_FIXED_WIDTH,
        margin = 4,
        text_dx = 8,
        text_dy = 3
    }

fun chip_width(f: !Font, r: !Rend, label: !Buf, look: ChipLook): PxSumNat = let
    val n = buf_len(label)
    val tw = (
        if igt(n, 0) then
            font_width_buf(f, r, label, n)
        else
            look.empty_w
    ): PxNat
    val wide = max(look.min_w, arith_add(tw, look.pad_w))
in
    case+ look.cap of
    | ChipCapped() => min(look.cap_w, wide)
    | ChipUncapped() => wide
end

fun chip_box(r: !Rend, x: PxSumNat, y: UiIn, w: PxSumNat, h: PxSumNat, look: ChipLook): void = let
    val () = ui_draw_shadow(r, x, y, w, h, look.radius)
in
    case+ look.corner of
    | ChipRound() => rend_rrect_ex(
            r,
            x,
            y,
            w,
            h,
            look.radius,
            look.radius,
            look.radius,
            look.radius,
            look.fill,
            look.fill,
            1,
            look.edge,
            1
        )
    | ChipSquare() => let
            val () = rend_rect(r, x, y, w, h, look.fill)
        in
            ui_draw_border(r, x, y, w, h, 1, look.edge)
        end
end

(* The box is as far right as want_x, but inside the window of width win; y is its top. *)
fun ui_draw_chip(
    f: !Font,
    r: !Rend,
    win: PxPos,
    want_x: PxSum,
    y: UiIn,
    h: PxSumNat,
    label: !Buf,
    look: ChipLook
): void = let
    val w = chip_width(f, r, label, look)
    val x = max(look.margin, min(arith_sub(win, arith_add(w, look.margin)), want_x))
    val () = chip_box(r, x, y, w, h, look)
    val n = buf_len(label)
in
    if igt(n, 0) then
        (* why: the drawn width is not needed after painting *)
        seen_int(font_draw_buf(
            f,
            r,
            arith_add(x, look.text_dx),
            arith_add(y, look.text_dy),
            label,
            n,
            col_heading()
        ))
    else
        ()
end

fun draw_tab_tooltip_buf(
    f: !Font,
    r: !Rend,
    w: PxPos,
    th: ChromeTopH,
    bx: PxSum,
    tbuf: !Buf
): void =
    if igt(buf_len(tbuf), 0) then
        ui_draw_chip(
            f,
            r,
            w,
            bx,
            arith_add(th, 4),
            arith_add(font_line_h(f), 10),
            tbuf,
            chip_look_tooltip()
        )
    else
        ()

fun draw_tab_tooltip(f: !Font, r: !Rend, s: &App_record, w: PxPos): void =
    if not(is_drag_none(s.drag)
        andalso is_menu_none(s.menu)
        andalso is_prompt_none(s.prompt)
        andalso no_modal_open(s)
        andalso ige(s.hovery, 0)
        andalso ilt(s.hovery, s.tb_h))
    then
        ()
    else let
        val mid = pane_mid(side_open_w(s), w)
        val pane = strip_pane_at(s, mid, s.hoverx)
        val flt = (if is_on(s.split) then pane else ~1): int
        val total = tabs_len(s.tabs)
        val @(st, _) = pane_strip(s, w, mid, pane, total)
        val run = tab_strip_run(st, (strip_memo(s, pane)).scroll)
        var ti: int = 0;
        var bx: PxSum = 0;
        var over: bool = false
        val () = tab_hover_run(f, r, s.tabs, run, s.hoverx, flt, s.tab_pane, ti, bx, over)
    in
        if over then let
            var tbuf = buf_make(128)
            val () = tabs_get_title(s.tabs, tab_ix(ti), tbuf)
            val () = draw_tab_tooltip_buf(f, r, w, s.tb_h, bx, tbuf)
        in
            buf_free(tbuf)
        end else
            ()
    end

fun draw_file_drag_buf(f: !Font, r: !Rend, w: PxPos, hx: Px, hy: PxSum, nbuf: !Buf): void =
    ui_draw_chip(
        f,
        r,
        w,
        arith_add(hx, 12),
        max(4, arith_add(hy, 8)),
        24,
        nbuf,
        chip_look_file_drag()
    )

fun draw_file_drag_name(s: &App_record, pbuf: !Buf, nbuf: &Buf >> Buf): void =
    if is_dir_mark(meta_dir(s.tmeta, s.dragi), DirNo) then
        base_name_no_md(pbuf, nbuf)
    else
        base_name(pbuf, nbuf)

fun draw_file_drag_ghost(f: !Font, r: !Rend, s: &App_record, w: PxPos): void =
    if ige(s.dragi, 0) andalso ilt(s.dragi, s.tn) then let
        var pbuf = buf_make(128);
        var nbuf = buf_make(64)
        val () = row_path(s.tree, s.tmeta, s.dragi, pbuf)
        val () = draw_file_drag_name(s, pbuf, nbuf)
        val () = draw_file_drag_buf(f, r, w, s.hoverx, s.hovery, nbuf)
        val () = buf_free(pbuf)
    in
        buf_free(nbuf)
    end else
        ()

fun draw_file_drag_sidebar_target(r: !Rend, s: &App_record, h: PxPos): void = let
    val row = tree_source_at_y(s, s.hovery)
    val valid = ige(row, 0) andalso ilt(row, s.tn) andalso ine(row, s.dragi)
    val top_y = tree_top_y_of(s)
in
    if valid andalso is_dir_mark(meta_dir(s.tmeta, row), DirYes) then let
        val row_h = tree_row_h(s)
        val first = s.treescroll
        val at = tree_view_index_of_source(s, row)
    in
        (* a row above the first one shown, or one that is not in the list, has no place *)
        if at < first then
            ()
        else let
            val ry = docpx_window(top_y, docpx_rows(arith_sub(at, first), row_h), 0LL)
        in
            if ry < h then
                ui_draw_border(r, 6, ry, arith_sub(s.sidew, 12), row_h, 2, col_accent())
            else
                ()
        end
    end else if not(valid) andalso ige(s.hovery, s.tb_h) then
        ui_draw_border(
            r,
            4,
            arith_add(s.tb_h, 2),
            arith_sub(s.sidew, 8),
            arith_sub(arith_sub(h, s.tb_h), 4),
            1,
            col_accent()
        )
    else
        ()
end

fun draw_file_drag_overlay(f: !Font, r: !Rend, s: &App_record, w: PxPos, h: PxPos): void =
    if is_drag_file(s.drag) then let
        val sidew = side_open_w(s)
        val mid = pane_mid(sidew, w)
        val th = s.tb_h
        val eh = arith_sub(h, th)
    in
        if ilt(s.hoverx, sidew) then
            draw_file_drag_sidebar_target(r, s, h)
        else if is_on(s.split) then (
            if ige(s.hoverx, mid) then
                draw_drop_target(f, r, mid, th, arith_sub(w, mid), eh, "Sag Bolmede Ac")
            else
                draw_drop_target(f, r, sidew, th, arith_sub(mid, sidew), eh, "Sol Bolmede Ac")
        ) else
            draw_drop_target(f, r, sidew, th, arith_sub(w, sidew), eh, "Bolmede Ac");
        draw_file_drag_ghost(f, r, s, w)
    end else
        ()
