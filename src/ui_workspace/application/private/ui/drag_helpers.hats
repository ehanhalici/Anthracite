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
   (total) and the part of it one page shows (vis). Each surface builds its own; the thumb's
   length and place follow ui_scroll_bar's. *)
typedef ScrollTrack = @{
    top = int,
    track_h = int,
    total = int,
    vis = int
}

(* Whether a press landed on the thumb (the grab keeps its offset) or beside it (the thumb
   comes to the pointer). *)
datatype ScrollHit =
    | ScrollOnThumb
    | ScrollOffThumb

(* A press: where it landed, the grab offset to keep for the drag, and the scroll it leads to
   (the unchanged scroll when it landed on the thumb). *)
typedef ScrollPress = @{
    hit = ScrollHit,
    grab = int,
    scroll = int
}

fun scrollbar_thumb_len(t: ScrollTrack): int = imax(18, idiv(imul(t.track_h, t.vis), t.total))

(* The thumb's offset and length in the track, as ui_scroll_bar draws them. *)
fun scrollbar_thumb_metrics(
    t: ScrollTrack,
    scroll: int,
    out_off: &int >> _,
    out_len: &int >> _
): void =
    if ile(t.total, t.vis) orelse ile(t.vis, 0) orelse ile(t.track_h, 0) then
        (out_off := 0; out_len := t.track_h)
    else let
        val tlen = scrollbar_thumb_len(t)
        val max_sc = isub(t.total, t.vis)
        (* clamp: a track no longer than the thumb leaves no travel; the thumb then sits at the start *)
        val max_tr = imax(0, isub(t.track_h, tlen))
        (* clamp: a scroll above the top puts the thumb at the track start, one past the end at the track end *)
        val off = idiv(imul(imax(0, imin(scroll, max_sc)), max_tr), max_sc)
    in
        out_off := off;
        out_len := tlen
    end

(* The scroll a drag with the pointer at y and the grab kept leads to. *)
fun scrollbar_drag(t: ScrollTrack, y: int, grab: int): int =
    if ile(t.total, t.vis) orelse ile(t.vis, 0) then
        0
    else let
        val tlen = scrollbar_thumb_len(t)
        val max_sc = isub(t.total, t.vis)
        val max_tr = imax(1, isub(t.track_h, tlen))
        (* clamp: a drag above or below the track keeps the thumb on the track *)
        val thumb_y = imax(0, imin(max_tr, isub(isub(y, t.top), grab)))
    in
        idiv(imul(thumb_y, max_sc), max_tr)
    end

(* A press at y with the content at scroll: on the thumb it keeps the grab and the scroll;
   beside it the thumb is centred on the pointer and the scroll jumps. *)
fun scrollbar_press(t: ScrollTrack, scroll: int, y: int): ScrollPress = let
    var toff: int = 0;
    var tlen: int = 0
    val () = scrollbar_thumb_metrics(t, scroll, toff, tlen)
    val ty = iadd(t.top, toff)
in
    if ige(y, ty) andalso ilt(y, iadd(ty, tlen)) then
        @{hit = ScrollOnThumb(), grab = isub(y, ty), scroll = scroll}
    else let
        val grab = idiv(tlen, 2)
    in
        @{hit = ScrollOffThumb(), grab = grab, scroll = scrollbar_drag(t, y, grab)}
    end
end

fun doc_pane_total_h(s: &App_record, pane: int): int =
    if ieq(pane, 1) then
        s.doc_h_right
    else
        s.doc_h_left

fun doc_pane_tab_idx(s: &App_record, pane: int): int =
    if ieq(pane, 1) andalso is_on(s.split) then
        s.righti
    else
        s.active

fun doc_scroll_track(s: &App_record, pane: int, h: int): ScrollTrack = let
    val track_h = imax(1, isub(h, s.doc_top_y))
in
    @{top = s.doc_top_y, track_h = track_h, total = doc_pane_total_h(s, pane), vis = track_h}
end

fun begin_doc_scroll_drag_tabs(s: &App_record >> _, ts: Tabs, pane: int, y: int, h: int): Tabs = let
    val idx = doc_pane_tab_idx(s, pane)
    val p = scrollbar_press(doc_scroll_track(s, pane, h), tabs_get_scroll(ts, idx), y)
    val () = s.focus := toggle_of(ieq(pane, 1))
    val () = s.drag := DragDocScroll
    val () = s.scroll_drag_pane := pane
    val () = s.scroll_drag_grab_y := p.grab
in
    case+ p.hit of
    | ScrollOnThumb() => ts
    | ScrollOffThumb() => tabs_set_scroll(ts, idx, p.scroll)
end

fun motion_doc_scroll(s: &App_record >> _, y: int): void = let
    val pane = s.scroll_drag_pane
    val idx = doc_pane_tab_idx(s, pane)
    val nsc = scrollbar_drag(doc_scroll_track(s, pane, s.last_h), y, s.scroll_drag_grab_y)
    val ts = s.tabs;
    val () = s.tabs := TNil()
    val ts2 = tabs_set_scroll(ts, idx, nsc)
    val ph = s.tabs;
    val () = s.tabs := ts2
in
    tabs_free(ph)
end

(* The tree's bar: the thumb is sized by the rows a page shows, not by the track. *)
fun tree_scroll_track(s: &App_record, h: PxSumPos): ScrollTrack = let
    val top_y = tree_top_y_of(s)
in
    @{
        top = top_y,
        track_h = max(1, arith_sub(h, top_y)),
        total = tree_visible_count(s),
        vis = tree_page_rows(s, h)
    }
end

fun begin_tree_scroll_drag(s: &App_record >> _, y: int, h: PxSumPos): void = let
    val p = scrollbar_press(tree_scroll_track(s, h), s.treescroll, y)
    val () = s.drag := DragTreeScroll
    val () = s.scroll_drag_grab_y := p.grab
in
    case+ p.hit of
    | ScrollOnThumb() => ()
    | ScrollOffThumb() => s.treescroll := p.scroll
end

fun motion_tree_scroll(s: &App_record >> _, y: int): void =
    s.treescroll := scrollbar_drag(tree_scroll_track(s, s.last_h), y, s.scroll_drag_grab_y)

(* The results' bar: a press beside the thumb brings the thumb to the pointer, as the tree's. *)
fun search_scroll_track(s: &App_record): ScrollTrack = let
    val top_y = s.search_layout.resultsTop
in
    @{
        top = top_y,
        track_h = max(1, arith_sub(s.last_h, top_y)),
        total = search_visible_count(s.hmeta, s.ixq),
        vis = s.search_layout.rows
    }
end

fun motion_search_scroll(s: &App_record >> _, y: int): void =
    s.hscroll := scrollbar_drag(search_scroll_track(s), y, s.scroll_drag_grab_y)

fun begin_search_scroll_drag(s: &App_record >> _, y: int): void = let
    val p = scrollbar_press(search_scroll_track(s), s.hscroll, y)
    val () = s.drag := DragSearchScroll
    val () = s.scroll_drag_grab_y := p.grab
in
    case+ p.hit of
    | ScrollOnThumb() => ()
    | ScrollOffThumb() => s.hscroll := p.scroll
end

fun begin_editor_pan_tabs(s: &App_record >> _, ts: !Tabs, pane: int, y: int): void = let
    val idx = doc_pane_tab_idx(s, pane)
    val () = s.focus := toggle_of(ieq(pane, 1))
    val () = s.drag := DragEditorPan
    val () = s.scroll_drag_pane := pane
    val () = s.pan_start_y := y
in
    s.pan_start_scroll := tabs_get_scroll(ts, idx)
end

fun motion_editor_pan(s: &App_record >> _, y: int): void = let
    val pane = s.scroll_drag_pane
    val idx = doc_pane_tab_idx(s, pane)
    val total = doc_pane_total_h(s, pane)
    val track_h = imax(1, isub(s.last_h, s.doc_top_y))
    (* clamp: a document shorter than the pane has no scroll range *)
    val max_sc = imax(0, isub(total, track_h))
    val dy = isub(y, s.pan_start_y)
    (* clamp: a pan past the top or the bottom of the document stops at the end *)
    val nsc = imax(0, imin(max_sc, isub(s.pan_start_scroll, dy)))
    val ts = s.tabs;
    val () = s.tabs := TNil()
    val ts2 = tabs_set_scroll(ts, idx, nsc)
    val ph = s.tabs;
    val () = s.tabs := ts2
in
    tabs_free(ph)
end

fun draw_tab_tooltip_buf(
    f: !Font,
    r: !Rend,
    w: PxPos,
    th: ChromeTopH,
    bx: PxSum,
    tbuf: !Buf
): void = let
    val tlen = buf_len(tbuf)
in
    if igt(tlen, 0) then let
        val tw = font_width_buf(f, r, tbuf, tlen)
        val pw = max(80, arith_add(tw, 20))
        val ph = arith_add(font_line_h(f), 10)
        val px = max(8, min(arith_sub(w, arith_add(pw, 8)), bx))
        val py = arith_add(th, 4)
        val () = ui_draw_shadow(r, px, py, pw, ph, 6)
        val () =
            rend_rrect_ex(r, px, py, pw, ph, 6, 6, 6, 6, col_menu(), col_menu(), 1, col_line(), 1)
    in
        (* why: the drawn width is not needed after painting *)
        seen_int(font_draw_buf(
            f,
            r,
            arith_add(px, 10),
            arith_add(py, 5),
            tbuf,
            tlen,
            col_heading()
        ))
    end else
        ()
end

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
        var ti: int = ~1;
        var bx: PxSum = 0;
        var over: bool = false
        val () = tab_hover_run(f, r, s.tabs, run, s.hoverx, flt, s.tab_pane, ti, bx, over)
    in
        if ige(ti, 0) andalso over then let
            var tbuf = buf_make(128)
            val () = tabs_get_title(s.tabs, ti, tbuf)
            val () = draw_tab_tooltip_buf(f, r, w, s.tb_h, bx, tbuf)
        in
            buf_free(tbuf)
        end else
            ()
    end

fun draw_file_drag_buf(f: !Font, r: !Rend, w: PxPos, hx: Px, hy: PxSum, nbuf: !Buf): void = let
    val nlen = buf_len(nbuf)
    val tw = (
        if igt(nlen, 0) then
            font_width_buf(f, r, nbuf, nlen)
        else
            0
    ): PxNat
    val gw = max(48, arith_add(tw, 16))
    val gx = max(4, min(arith_sub(w, arith_add(gw, 4)), arith_add(hx, 12)))
    val gy = max(4, arith_add(hy, 8))
    val () = ui_draw_shadow(r, gx, gy, gw, 24, 6)
    val () =
        rend_rrect_ex(r, gx, gy, gw, 24, 6, 6, 6, 6, col_menu(), col_menu(), 1, col_accent(), 1)
in
    if igt(nlen, 0) then
        (* why: the drawn width is not needed after painting *)
        seen_int(font_draw_buf(f, r, arith_add(gx, 8), arith_add(gy, 3), nbuf, nlen, col_heading()))
    else
        ()
end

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
        val vr = isub(tree_view_index_of_source(s, row), s.treescroll)
        val row_h = tree_row_h(s)
        val ry = iadd(top_y, imul(vr, row_h))
    in
        if ige(ry, top_y) andalso ilt(ry, h) then
            ui_draw_border(r, 6, ry, arith_sub(s.sidew, 12), row_h, 2, col_accent())
        else
            ()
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
