(* ---- Using the settings window -------------------------------------------------- *)

fun settings_open_window(s: &App_record >> _): void = let
    val () = s.settings_open := On
    val () = s.settings_scroll := 0
    val () = s.menu := MenuNone
    val () = s.prompt := PromptNone
in
    s.qfocus := Off
end

fun settings_close(pf: !Ingress | s: &App_record >> _): void = let
    val () = s.settings_open := Off
    val () = s.drag := DragNone
in
    save_app_session(pf | s)
end

(* The choice is saved with the preferences. *)
fun apply_tree_sort(s: &App_record >> _, sort: TreeSort): void = let
    val () = s.tree_sort := sort
    val () = s.treescroll := 0
in
    s.treedirty := On
end

(* The choice of o is kept at once; every reader of s.run sees it from the next frame, and
   the ones that live elsewhere (the workers, the store of closed tabs) are told now. *)
fun settings_apply(pf: !Ingress | s: &App_record >> _, o: Opt): void =
    case+ o of
    | OptSearch() => let
            val n: int = s.run.search_threads
            val () = workers_set_search(igt(n, 1))
        in
            workers_set_search_limit(if igt(n, 1) then n else 0)
        end
    | OptWrap() => workers_set_wrap(opt_on(s.run, OptWrap))
    | OptTabCache() => let
            (* The store of closed tabs starts again, empty: what it held is released. *)
            val old = s.closed
            val () = s.closed := closed_docs_make(toggle_of(opt_on(s.run, OptTabCache)))
        in
            closed_docs_free(old)
        end
    | OptClosedMax() => trim_closed(s)
    | OptClosedMb() => trim_closed(s)
    | OptTreeRow() => s.treedirty := On
    | OptAutosaveOn() => ()
    | OptAutosave() => ()
    | OptWorkers() => ()
    | OptTreeIndent() => ()
    | OptTipMs() => ()
    | OptMergeScale() => ()
    | OptMergeContext() => ()
    | OptIndent() => ()
    | OptPageLines() => ()
    | OptWheelPx() => ()
    | OptWheelRows() => ()
    | OptDoubleClick() => ()
    | OptTraceFrames() => ()
    | OptTraceMetrics() => ()
    | OptJitter() => ()
    | OptCounters() => ()
    | OptWrapColumns() => ()
    | OptCursorShape() => ()
    | OptPeekLines() => ()
    | OptPeekColumns() => ()

fun settings_choose(pf: !Ingress | s: &App_record >> _, o: Opt, v: int): void = let
    val () = s.run := opt_set(s.run, o, v)
    val () = settings_apply(pf | s, o)
in
    save_app_prefs(pf | s)
end

fun config_select_font(pf: !Ingress | s: &App_record >> _, f: !Font, sel_fi: int): void =
    if ige(sel_fi, 0) andalso ilt(sel_fi, s.fcnt) then (
        case+ path_meta_row(s.fmeta, sel_fi) of
        | ~Some_vt(row) => let
                val poff = row.path_off
                val plen = row.path_len
                val () = buffer_clear(s.font_path)
                val () = buffer_append_range(s.font_path, s.fpaths, poff, iadd(poff, plen))
                val () = font_load_report(pf | f, buffer_c_string(s.font_path))
                val () = font_set_px(f, s.fontpx)
                val () = s.font_idx := 1
                val () = s.btnw := 0
                val () = save_app_session(pf | s)
            in
                ()
            end
        | ~None_vt() => ()
    ) else
        ()

fun settings_change_vault(pf: !Ingress | s: &App_record >> _): void = let
    val () = settings_close(pf | s)
    val () = config_list_vaults(pf | s.vpaths, s.vnames, s.vmeta, s.vcnt)
in
    s.vault_select := On
end

fun button_pressed(g: SettingsGeo, top: int, x: int, y: int): bool =
    settings_hover(x, y, g.cx, top, imin(g.button_w, g.cw), g.btn_h)

(* -1, 0 or 1: the stepper button under the press. *)
fun step_pressed(g: SettingsGeo, top: int, x: int, y: int): [d:int | ~1 <= d; d <= 1] int(d) = let
    val by = iadd(top, 6)
in
    if settings_hover(x, y, step_minus_x(g), by, g.btn_h, g.btn_h) then
        ~1
    else if settings_hover(x, y, step_plus_x(g), by, g.btn_h, g.btn_h) then
        1
    else
        0
end

fun switch_pressed(g: SettingsGeo, top: int, x: int, y: int): bool =
    settings_hover(x, y, switch_x(g), iadd(top, 6), g.switch_w, g.btn_h)

fun slider_pressed(g: SettingsGeo, top: int, x: int, y: int): bool =
    settings_hover(
        x,
        y,
        g.cx,
        isub(slider_track_y(g, top), SETTINGS_SLIDER_HIT_PAD),
        iadd(settings_slider_w(g), 1),
        SETTINGS_SLIDER_HIT_H
    )

fun press_step(pf: !Ingress | s: &App_record >> _, o: Opt, step: int): void =
    if ieq(step, 0) then
        ()
    else let
        val v: int = opt_get(s.run, o)
        val next = (
            if igt(step, 0) then
                iadd(v, opt_step_up(o, v))
            else
                isub(v, opt_step_down(o, v))
        ): int
        (* clamp: a step past an end of the range stops there *)
        val bounded = imax(opt_min(o), imin(opt_limit(o), next))
    in
        if ine(bounded, v) then
            settings_choose(pf | s, o, bounded)
        else
            ()
    end

fun press_choice(
    pf: !Ingress | s: &App_record >> _,
    g: SettingsGeo,
    o: Opt,
    top: int,
    x: int,
    y: int
): void =
    if opt_is_switch(o) then (
        if switch_pressed(g, top, x, y) then
            settings_choose(pf | s, o, if opt_on(s.run, o) then 0 else 1)
        else
            ()
    ) else
        press_step(pf | s, o, step_pressed(g, top, x, y))

(* The view, the split and the sidebar belong to the session. *)
fun press_read_mode(pf: !Ingress | s: &App_record >> _): void = let
    val () = s.viewmode := (
        if is_view_edit(s.viewmode) then
            ViewRead
        else
            ViewEdit
    )
in
    save_app_session(pf | s)
end

fun press_sidebar(pf: !Ingress | s: &App_record >> _): void = let
    val () = s.side := (
        if is_side_none(s.side) then
            SideFiles
        else
            SideNone
    )
in
    save_app_session(pf | s)
end

fun press_sidebar_width{d:int | ~1 <= d; d <= 1}(
    pf: !Ingress | s: &App_record >> _,
    step: int(d)
): void =
    if step = 0 then
        ()
    else let
        val widest = max(UI_SIDEBAR_MIN_WIDTH, arith_ndiv(s.last_w, 2))
        val next = arith_add(s.sidew, arith_mul(step, SETTINGS_SIDEW_STEP))
        val () = s.sidew := max(UI_SIDEBAR_MIN_WIDTH, min(widest, next))
    in
        save_app_session(pf | s)
    end

fun press_sort(pf: !Ingress | s: &App_record >> _, code: int): void = let
    val () = apply_tree_sort(s, tree_sort_of_code(code))
in
    save_app_prefs(pf | s)
end

fun press_editor_slider(s: &App_record >> _, g: SettingsGeo, x: int): void = let
    val () = s.settings_drag_px := s.fontpx
    val () = s.drag := DragEditorFontSlider
    val () = s.fontpx := settings_slider_px(x, g)
in
    s.btnw := 0
end

fun press_doc_slider(s: &App_record >> _, g: SettingsGeo, x: int): void = let
    val () = s.drag := DragDocFontSlider
in
    s.doc_fontpx := settings_slider_px(x, g)
end

(* The press fell inside the item whose top edge is at top. *)
fun press_item(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    g: SettingsGeo,
    it: SetItem,
    top: int,
    x: int,
    y: int
): void =
    case+ it.kind of
    | ItemHeading() => ()
    | ItemNote() => ()
    | ItemVaultPath() => ()
    | ItemVaultButton() =>
        if button_pressed(g, top, x, y) then
            settings_change_vault(pf | s)
        else
            ()
    | ItemSortRow() => press_sort(pf | s, it.n)
    | ItemReadMode() =>
        if switch_pressed(g, top, x, y) then
            press_read_mode(pf | s)
        else
            ()
    | ItemSplit() =>
        if switch_pressed(g, top, x, y) then
            toggle_split_pane(pf | s)
        else
            ()
    | ItemSidebar() =>
        if switch_pressed(g, top, x, y) then
            press_sidebar(pf | s)
        else
            ()
    | ItemSidebarWidth() => press_sidebar_width(pf | s, step_pressed(g, top, x, y))
    | ItemEditorSize() =>
        if slider_pressed(g, top, x, y) then
            press_editor_slider(s, g, x)
        else
            ()
    | ItemDocSize() =>
        if slider_pressed(g, top, x, y) then
            press_doc_slider(s, g, x)
        else
            ()
    | ItemFontRow() => config_select_font(pf | s, f, it.n)
    | ItemChoice() => press_choice(pf | s, g, it.opt, top, x, y)
    | ItemKeysButton() =>
        if button_pressed(g, top, x, y) then
            config_load_keybindings(pf | s.keymap)
        else
            ()
    | ItemKeyRow() => ()

fun press_items_from{k:nat} .<k>. (
    pf: !Ingress | left: int(k),
    s: &App_record >> _,
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    i: int,
    top: int,
    x: int,
    y: int
): void =
    if left = 0 then
        ()
    else let
        val it = settings_item(s, i)
        val h = item_height(f, r, g, it)
    in
        if ige(y, top) andalso ilt(y, iadd(top, h)) then
            press_item(pf | s, f, g, it, top, x, y)
        else
            press_items_from(pf | left - 1, s, f, r, g, iadd(i, 1), iadd(top, h), x, y)
    end

(* The category of the left column under (x, y), ~1 when none. *)
fun settings_nav_at(g: SettingsGeo, x: int, y: int): int =
    if settings_hover(
        x,
        y,
        arith_add(g.mx, 8),
        g.cy,
        arith_sub(g.nav_w, 16),
        arith_mul(g.row_h, SETTINGS_TABS)
    )
    then
        idiv(isub(y, g.cy), g.row_h)
    else
        ~1

fun settings_select_tab(s: &App_record >> _, i: int): void = let
    val () = s.settings_tab := settings_tab_at(i)
in
    s.settings_scroll := 0
end

(* The scroll bar's track: the whole content area, the page the thumb stands for. *)
fun settings_scroll_track(f: !Font, r: !Rend, g: SettingsGeo, s: &App_record): ScrollTrack =
    @{top = g.cy, track_h = g.ch, total = settings_content_h(f, r, g, s), vis = g.ch}

(* A press on the scroll bar's column: the thumb is grabbed where it is held, a press beside it
   brings the thumb to the pointer. *)
fun settings_scroll_press(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record >> _,
    y: int
): void = let
    val p = scrollbar_press(settings_scroll_track(f, r, g, s), s.settings_scroll, y)
    val () = s.scroll_drag_grab_y := p.grab
in
    case+ p.hit of
    | ScrollOnThumb() => ()
    | ScrollOffThumb() => s.settings_scroll := p.scroll
end

(* A drag of the scroll bar keeps the grab the press took. *)
fun settings_scroll_drag(f: !Font, r: !Rend, g: SettingsGeo, s: &App_record >> _, y: int): void =
    s.settings_scroll := scrollbar_drag(settings_scroll_track(f, r, g, s), y, s.scroll_drag_grab_y)

fun settings_press_content(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    x: int,
    y: int
): void =
    if ige(x, arith_sub(arith_add(g.mx, g.dw), SETTINGS_BAR_W))
        andalso igt(settings_content_h(f, r, g, s), g.ch)
    then let
        val () = s.drag := DragSettingsScroll
    in
        settings_scroll_press(f, r, g, s, y)
    end else if ilt(x, arith_sub(g.cx, 9)) then
        ()
    else let
        val n = app_nat_gate(settings_count(s))
    in
        if n >= 0 then
            press_items_from(pf | n, s, f, r, g, 0, isub(g.cy, s.settings_scroll), x, y)
        else
            ()
    end

fun settings_press(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxPos,
    h: PxSumPos
): void = let
    val () = font_set_px(f, settings_font_px(s, w, h))
    val g = settings_geo(f, r, w, h)
    val tab = settings_nav_at(g, x, y)
    val () =
        if settings_hover(x, y, g.close_x, g.close_y, g.btn_h, g.btn_h) then
            settings_close(pf | s)
        else if ige(tab, 0) then
            settings_select_tab(s, tab)
        else if ige(y, g.cy)
            andalso ilt(y, arith_add(g.cy, g.ch))
            andalso ilt(x, arith_add(g.mx, g.dw))
        then
            settings_press_content(pf | s, f, r, g, x, y)
        else
            ()
in
    font_set_px(f, s.fontpx)
end

(* A drag of one of the window's sliders or of its scroll bar. *)
fun settings_drag(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    x: int,
    y: int,
    w: PxPos,
    h: PxSumPos
): void = let
    val () = font_set_px(f, settings_font_px(s, w, h))
    val g = settings_geo(f, r, w, h)
    val () =
        if is_drag_editor_font_slider(s.drag) then
            (s.fontpx := settings_slider_px(x, g); s.btnw := 0)
        else if is_drag_doc_font_slider(s.drag) then
            s.doc_fontpx := settings_slider_px(x, g)
        else if is_drag_settings_scroll(s.drag) then
            settings_scroll_drag(f, r, g, s, y)
        else
            ()
in
    font_set_px(f, s.fontpx)
end

fun settings_scroll_by(s: &App_record >> _, delta: int): void =
    (* clamp: scrolling above the top stops there; the drawing bounds the end *)
    s.settings_scroll := imax(0, iadd(s.settings_scroll, delta))

fun settings_key(pf: !Ingress | s: &App_record >> _, k: !KeyPress): void =
    if key_press_is(k, KeyEscape) then
        settings_close(pf | s)
    else
        ()
