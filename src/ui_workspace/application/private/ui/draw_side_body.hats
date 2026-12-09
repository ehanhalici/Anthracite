staload "data_font/text/font_text_draw.sats"

fun draw_side_body(f: !Font, r: !Rend, s: &App_record, h: PxPos): void =
    if is_side_search(s.side) then
        draw_sidebar_search(f, r, s, s.sidew, h)
    else if is_side_files(s.side) then
        draw_sidebar_files(f, r, s, s.sidew, h)
    else
        ()

fun draw_side(pf: !Ingress | f: !Font, r: !Rend, a: !App, h: PxPos): void =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.fontpx)
            val () = draw_side_frame(r, s, h)
            val () =
                if is_side_files(s.side) then
                    draw_explorer_header(f, r, s)
                else if is_side_search(s.side) then
                    ()
                else
                    draw_side_title(f, r, s)
            val () = ensure_tree_fresh(pf | s)
            val () = draw_side_body(f, r, s, h)
            val () = rend_clip_pop(r)
        in
            fold@(a)
        end

fun ui_draw_menu(f: !Font, r: !Rend, a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.fontpx)
            val mw = menu_width_shown(s)
            val checked = (
                case+ s.menu_var of
                | MenuVarSort() => tree_sort_code(s.tree_sort)
                | MenuVarEditText() => ~1
                | MenuVarImage() => ~1
                | MenuVarReadText() => ~1
                | MenuVarTreeItem() => ~1
                | MenuVarTreeEmpty() => ~1
            ): int
            val () =
                if not(is_menu_none(s.menu)) then
                    draw_menu_v2(
                        f,
                        r,
                        s.menu_var,
                        s.menu_sub,
                        s.menux,
                        s.menuy,
                        mw,
                        s.menu_sub_x,
                        s.menu_sub_y,
                        s.menu_sub_w,
                        s.hoverx,
                        s.hovery,
                        checked
                    )
                else
                    ()
        in
            fold@(a)
        end

fun label_px(f: !Font, r: !Rend, text: string): PxNat =
    font_width(f, r, c_str_ptr(text), c_strlen(text))

fun wider(a: int, b: int): int = if igt(a, b) then a else b

fun icon_slot(f: !Font, r: !Rend, text: string): int = arith_add(label_px(f, r, text), 44)

fun side_btn_width(f: !Font, r: !Rend): PxNat = UI_TOPBAR_ICON_SZ

fun mode_slot(f: !Font, r: !Rend, text: string): PxSumNat = arith_add(label_px(f, r, text), 38)

fun mode_btn_width(f: !Font, r: !Rend): PxSumNat =
    max(mode_slot(f, r, "Düzenle"), mode_slot(f, r, "Okuma"))

fun menu_slot(f: !Font, r: !Rend, text: string): int = arith_add(label_px(f, r, text), 36)

fun menu_w_pair(f: !Font, r: !Rend, a: string, b: string): int =
    wider(menu_slot(f, r, a), menu_slot(f, r, b))

fun menu_w_text(f: !Font, r: !Rend): int =
    wider(menu_slot(f, r, "Biçimlendirmeyi Temizle"), menu_w_pair(f, r, "Yapıştır", "Kopyala"))

fun menu_w_image(f: !Font, r: !Rend): int =
    wider(
        menu_slot(f, r, "Dokümandan Kaldır"),
        menu_w_pair(f, r, "Dosya Konumunu Aç", "Görseli Kopyala")
    )

fun menu_w_tree(f: !Font, r: !Rend): int =
    wider(
        menu_w_pair(f, r, "Yeni Klasör Oluştur", "Yeni Dosya Oluştur"),
        menu_w_pair(f, r, "Yeniden Adlandır", "Sil")
    )

fun menu_width(f: !Font, r: !Rend): PxSumNat = menu_compute_width(f, r)

fun ensure_chrome(f: !Font, r: !Rend, s: &App_record >> _): void =
    if igt(s.btnw, 0) then
        ()
    else let
        val () = font_set_px(f, s.fontpx)
        val lh = font_line_h(f)
        val () = s.tb_h := chrome_topbar_h(lh)
        val () = s.hdr_h := chrome_hdr_h(lh)
        val () = s.btnw := side_btn_width(f, r)
        val () = s.modew := mode_btn_width(f, r)
    in
        s.menuw := menu_width(f, r)
    end

fun topbar_btn_x(idx: int): int =
    iadd(UI_TOPBAR_LEFT_PAD, imul(idx, iadd(UI_TOPBAR_ICON_SZ, UI_TOPBAR_ICON_GAP)))

fun topbar_mode_btn_x(w: int, modew: PxSumNat): int = isub(w, arith_add(modew, 10))

fun bar_hovered(s: &App_record, x: int, bw: int): bool =
    ige(s.hoverx, x)
        andalso ilt(s.hoverx, iadd(x, bw))
        andalso ige(s.hovery, 0)
        andalso ilt(s.hovery, s.tb_h)

fun draw_topbar_side_buttons(f: !Font, r: !Rend, s: &App_record): void = let
    val bw = s.btnw
    val iy = arith_div(arith_sub(s.tb_h, bw), 2)
    val x1 = topbar_btn_x(0)
    val x2 = topbar_btn_x(1)
    val x3 = topbar_btn_x(2)
    val () = ui_icon_only_button(
        f,
        r,
        UI_ICON_SIDEBAR,
        x1,
        iy,
        bw,
        toggle_of(is_side_files(s.side)),
        toggle_of(bar_hovered(s, x1, bw))
    )
    val () = ui_icon_only_button(
        f,
        r,
        UI_ICON_SEARCH,
        x2,
        iy,
        bw,
        toggle_of(is_side_search(s.side)),
        toggle_of(bar_hovered(s, x2, bw))
    )
    val () = ui_icon_only_button(
        f,
        r,
        UI_ICON_SETTINGS,
        x3,
        iy,
        bw,
        s.settings_open,
        toggle_of(bar_hovered(s, x3, bw))
    )
in
end

fun draw_topbar_chrome(f: !Font, r: !Rend, s: &App_record, w: int): void = let
    val th = s.tb_h
    val () = rend_rect(r, 0, 0, w, th, col_bar())
    val () = ui_divider(r, 0, isub(th, 1), w, Horizontal)
    val () = draw_topbar_side_buttons(f, r, s)
    val () =
        if not(is_side_none(s.side)) andalso ige(s.sidew, 124) then
            ui_divider(r, arith_sub(s.sidew, 1), 0, th, Vertical)
        else
            ui_divider(r, 118, 8, isub(th, 16), Vertical)
in
end

fun draw_chord_badge_buf(f: !Font, r: !Rend, th: int, bx: int, cb: !Buf): void = let
    val cblen = buf_len(cb)
    val cw = iadd(font_width_buf(f, r, cb, cblen), 14)
    val cx = isub(bx, iadd(cw, 8))
    val cy = imax(2, idiv(isub(th, imax(16, font_line_h(f))), 2))
in
    ui_badge(f, r, cx, cy, buffer_c_string(cb), col_side(), col_accent_hi())
end

fun draw_chord_badge(f: !Font, r: !Rend, th: int, bx: int, mods: int, key: int): void = let
    var cb = buf_make(32)
    val () = keymap_format_chord(mods, key, cb)
    val () = buffer_append_string(cb, " ...")
    val () = draw_chord_badge_buf(f, r, th, bx, cb)
in
    buf_free(cb)
end

fun draw_topbar_mode(f: !Font, r: !Rend, s: &App_record, w: int): void = let
    val is_edit = is_view_edit(s.viewmode)
    val text = if is_edit then "Düzenle" else "Okuma"
    val icon = if is_edit then UI_ICON_EDIT else UI_ICON_EYE
    val bx = topbar_mode_btn_x(w, s.modew)
    val by = 6
    val bh = imax(20, arith_sub(s.tb_h, 12))
    val hover = bar_hovered(s, bx, s.modew)
    val bg =
        if hover then
            col_surface_hi()
        else if not(is_edit) then
            col_accent_soft()
        else
            col_surface()
    val bdr = if not(is_edit) then col_accent() else col_line()
    val () =
        if is_on(s.chord_active) then
            draw_chord_badge(f, r, s.tb_h, bx, s.chord_mods, s.chord_key)
        else
            ()
    val () = rend_rrect_ex(r, bx, by, s.modew, bh, 6, 6, 6, 6, bg, bg, 1, bdr, 1)
    val icol =
        if not(is_edit) orelse hover then
            col_accent_hi()
        else
            col_muted()
    val tcol =
        if hover orelse not(is_edit) then
            col_heading()
        else
            col_text()
    val () = ui_draw_icon(f, r, icon, iadd(bx, 10), iadd(by, idiv(isub(bh, 12), 2)), 12, icol)
in
    ui_draw_fitted_text(f, r, bx, by, s.modew, bh, 28, 8, Off, text, tcol)
end

fun apply_jump_if(ts: Tabs, act: int, jline: int, jcol: int, jlen: int, now: Instant): Tabs =
    if ige(jline, 0) then
        tabs_jump_span(ts, act, jline, jcol, jlen, now)
    else
        ts

fun draw_split_tabs(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    th: int,
    tab_x0: int,
    mid: int,
    bx: int,
    act: int,
    righti: int,
    tab_pane: !Buf,
    hx: int,
    hy: int
): Tabs = let
    val left_w = imax(40, isub(isub(mid, 4), tab_x0))
    val () = rend_clip_push(r, tab_x0, 0, left_w, th)
    val ts_l = draw_tabrow_pane_hover(f, r, ts, tab_x0, left_w, act, 0, 0, tab_pane, hx, hy)
    val () = rend_clip_pop(r)
    val right_x0 = iadd(mid, 4)
    val right_w = imax(40, isub(isub(bx, 6), right_x0))
    val () = rend_clip_push(r, right_x0, 0, right_w, th)
    val ts_r = draw_tabrow_pane_hover(f, r, ts_l, right_x0, right_w, righti, 0, 1, tab_pane, hx, hy)
    val () = rend_clip_pop(r)
in
    ts_r
end

fun choose_tabrow(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    tab_x0: int,
    mid: int,
    bx: int,
    s: &App_record
): Tabs =
    if is_on(s.split) then
        draw_split_tabs(
            f,
            r,
            ts,
            s.tb_h,
            tab_x0,
            mid,
            bx,
            s.active,
            s.righti,
            s.tab_pane,
            s.hoverx,
            s.hovery
        )
    else let
        val avail_w = imax(60, isub(isub(bx, 6), tab_x0))
        val () = rend_clip_push(r, tab_x0, 0, avail_w, s.tb_h)
        val ts_out = draw_tabrow_pane_hover(
            f,
            r,
            ts,
            tab_x0,
            avail_w,
            pane_of(s.focus, s.active, s.righti),
            0,
            ~1,
            s.tab_pane,
            s.hoverx,
            s.hovery
        )
        val () = rend_clip_pop(r)
    in
        ts_out
    end

fun draw_pane_scroll_hover(s: &App_record, ox: int, pw: int): bool =
    ige(s.hoverx, isub(iadd(ox, pw), UI_SCROLLBAR_HIT_WIDTH))
        andalso ilt(s.hoverx, iadd(ox, pw))
        andalso ige(s.hovery, s.doc_top_y)

fun pane_hover_y(s: &App_record, ox: int, pw: int): int =
    if ige(s.hoverx, ox) andalso ilt(s.hoverx, iadd(ox, pw)) then
        s.hovery
    else
        ~1

fun draw_editor_right_pane(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    ts: Tabs,
    mid: int,
    rw: int,
    h: int
): Tabs =
    if is_on(s.split) then let
        val () = font_set_px(f, s.fontpx)
        val () = draw_pane_header(f, r, s, ts, mid, rw, s.righti, s.focus)
        val () = font_set_px(f, s.doc_fontpx)
        val doc_lh = font_line_h(f)
        val doc_oy = pane_content_top_y(f, r, ts, s.righti, mid, rw, doc_top_y_of(s), doc_lh)
        val doc_ph = imax(1, isub(h, doc_oy))
        val () = draw_pane_doc_title(f, r, s, ts, mid, rw, s.righti, doc_lh)
        val r_hov = draw_pane_scroll_hover(s, mid, rw)
        val r_drag = is_drag_doc_scroll(s.drag) andalso ieq(s.scroll_drag_pane, 1)
        val r_hy = pane_hover_y(s, mid, rw)
        var rh: int = 0
        val ts_out = draw_focus_pane(
            f,
            r,
            ts,
            s.righti,
            mid,
            doc_oy,
            rw,
            doc_ph,
            doc_lh,
            s.vault,
            s.cache,
            s.scratch,
            0,
            s.viewmode,
            toggle_of(r_hov),
            toggle_of(r_drag),
            r_hy,
            rh
        )
        val () = s.doc_h_right := rh
    in
        ts_out
    end else
        (s.doc_h_right := 0; ts)

fun draw_editor_left_pane(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    ts2: Tabs,
    ox: int,
    half: int,
    h: int
): Tabs = let
    val active_left = toggle_of(not(is_on(s.split)) orelse is_off(s.focus))
    val () = font_set_px(f, s.fontpx)
    val () = draw_pane_header(f, r, s, ts2, ox, half, s.active, active_left)
    val () = font_set_px(f, s.doc_fontpx)
    val doc_lh = font_line_h(f)
    val doc_oy = pane_content_top_y(f, r, ts2, s.active, ox, half, doc_top_y_of(s), doc_lh)
    val doc_ph = imax(1, isub(h, doc_oy))
    val () = s.doc_top_y := doc_oy
    val () = s.doc_vh := doc_ph
    val () = draw_pane_doc_title(f, r, s, ts2, ox, half, s.active, doc_lh)
    val l_hov = draw_pane_scroll_hover(s, ox, half)
    val l_drag = is_drag_doc_scroll(s.drag) andalso ieq(s.scroll_drag_pane, 0)
    val l_hy = pane_hover_y(s, ox, half)
    var lh_total: int = 0
    val ts3 = draw_focus_pane(
        f,
        r,
        ts2,
        s.active,
        ox,
        doc_oy,
        half,
        doc_ph,
        doc_lh,
        s.vault,
        s.cache,
        s.scratch,
        0,
        s.viewmode,
        toggle_of(l_hov),
        toggle_of(l_drag),
        l_hy,
        lh_total
    )
    val () = s.doc_h_left := lh_total
in
    ts3
end

fun search_jump_match_len(s: &App_record): int = let
    val r = s.selected_search_row
in
    if ige(r, 0) andalso ilt(r, s.hn) andalso not(search_row_is_header(s.hmeta, r)) then (
        case+ meta_quad(s.hmeta, r) of
        | ~Some_vt(q) => q.3
        | ~None_vt() => 0
    ) else
        0
end

fun consume_editor_jump(s: &App_record >> _, ts0: Tabs): Tabs = let
    val mlen =
        if ige(s.jump_line, 0) then
            search_jump_match_len(s)
        else
            0
    val ts = apply_jump_if(
        ts0,
        pane_of(s.focus, s.active, s.righti),
        s.jump_line,
        s.jump_col,
        mlen,
        s.now
    )
    val () =
        if ige(s.jump_line, 0) then (
            s.flash_until_ns := s.now + UI_NAVIGATION_FLASH_NS;
            s.editor_focused := On;
            s.cursor_pane := (
                if is_on(s.split) andalso is_on(s.focus) then
                    1
                else
                    0
            )
        ) else
            ()
    val () =
        if ige(s.jump_line, 0) then
            (s.jump_line := ~1; s.jump_col := ~1)
        else
            ()
in
    ts
end

fun draw_editor_panes(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    ox: int,
    half: int,
    w: int,
    h: int
): void = let
    val ts0 = s.tabs;
    val () = s.tabs := TNil()
    val ts = consume_editor_jump(s, ts0)
    val mid = iadd(ox, half)
    val right_w = imax(1, isub(w, mid))
    val () = sync_tab_pane(s.tab_pane, tabs_len(ts), s.split, s.righti)
    val () = validate_panes_len(s, tabs_len(ts))
    val () = app_sync_tab_hists(s, ts)
    val c_idx =
        if is_on(s.editor_focused) then (
            if is_on(s.split) andalso ieq(s.cursor_pane, 1) then
                s.righti
            else
                s.active
        ) else
            ~1
    val () = tabs_sync_cursor_focus(ts, is_on(s.editor_focused), c_idx)
    val ts2 = choose_tabrow(f, r, ts, topbar_tabs_x0(s), mid, topbar_mode_btn_x(w, s.modew), s)
    val ts3 = draw_editor_left_pane(f, r, s, ts2, ox, half, h)
    val ts4 = draw_editor_right_pane(f, r, s, ts3, mid, right_w, h)
    val ph = s.tabs;
    val () = s.tabs := ts4;
    val () = tabs_free(ph)
    val () = font_set_px(f, s.fontpx)
in
    if is_on(s.split) then
        ui_divider(r, mid, 0, h, Vertical)
    else
        ()
end

fun font_load_report(pf: !Ingress | f: !Font, path: string): void =
    if workspace_use_font_file(pf | f, path) then
        ()
    else
        report_failure("font_load", path)

(* Klasor zaten varsa basarilidir; mkdir hatasi yalnizca klasor yoksa raporlanir. *)
fun ensure_dir_report(pf: !Ingress | path: string): void =
    if ingress_is_dir(pf | path) then
        ()
    else if ingress_mkdir(pf | path) then
        ()
    else
        report_failure("vault_dir_create", path)

fun same_loaded_font(cur: !Buf, target: !Buf): bool = let
    val clen = buf_len(cur)
    val tlen = buf_len(target)
in
    if ile(clen, 0) orelse ile(tlen, 0) then
        false
    else if ieq(c_strcmp(buffer_c_string(cur), buffer_c_string(target)), 0) then
        true
    else if igt(clen, tlen) andalso buf_byte_is(cur, isub(isub(clen, tlen), 1), 47) then
        ends(cur, buffer_c_string(target))
    else
        false
end

fun load_font_if_needed(pf: !Ingress | f: !Font, s: &App_record): void =
    if ieq(s.font_idx, 0) andalso igt(buf_len(s.font_path), 0) then let
        var cur_prim = buf_make(256)
        var cur_fb = buf_make(256)
        val () = font_source_paths(f, cur_prim, cur_fb)
        val already = same_loaded_font(cur_prim, s.font_path)
        val () = buf_free(cur_prim)
        val () = buf_free(cur_fb)
        val () =
            if not(already) then
                font_load_report(pf | f, buffer_c_string(s.font_path))
            else
                ()
        val () = font_set_px(f, s.fontpx)
        val () = s.font_idx := 1
        val () = s.btnw := 0
    in
        ()
    end else
        ()
