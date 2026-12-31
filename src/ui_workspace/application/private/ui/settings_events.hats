(* ---- Using the settings window -------------------------------------------------- *)

fun settings_open_window(s: &App_record >> _): void = let
    val () = s.settings_open := On
    val () = s.settings_page := Off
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
            val n = s.run.search_threads
            val () = workers_set_search(toggle_of(n > 1))
        in
            workers_set_search_limit(if n > 1 then n else 0)
        end
    | OptWrap() => workers_set_wrap(toggle_of(opt_on(s.run, OptWrap)))
    | OptTabCache() => let
            (* The store of closed tabs starts again, empty: what it held is released. *)
            val old = s.closed
            val () = s.closed := closed_docs_make(toggle_of(opt_on(s.run, OptTabCache)))
        in
            pending_work_publish(closed_docs_free(old))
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

fun settings_choose(pf: !Ingress | s: &App_record >> _, o: Opt, v: Int): void = let
    val () = s.run := opt_set(s.run, o, v)
    val () = settings_apply(pf | s, o)
in
    save_app_prefs(pf | s)
end

fun settings_change_vault(pf: !Ingress | s: &App_record >> _): void = let
    val () = settings_close(pf | s)
    val () = s.vcnt := config_list_vaults(pf | s.vpaths, s.vnames, s.vmeta)
in
    s.vault_select := On
end

fun button_pressed(g: SettingsGeo, top: WindowY, x: SettingsSum, y: DragPos): bool =
    in_rect(x, y, g.cx, top, min(g.button_w, g.cw), g.btn_h)

(* -1, 0 or 1: the stepper button under the press. *)
fun step_pressed(
    g: SettingsGeo,
    top: WindowY,
    x: SettingsSum,
    y: DragPos
): [d:int | ~1 <= d; d <= 1] int(d) = let
    val by = control_y(g, top)
in
    if in_rect(x, y, step_minus_x(g), by, g.btn_h, g.btn_h) then
        ~1
    else if in_rect(x, y, step_plus_x(g), by, g.btn_h, g.btn_h) then
        1
    else
        0
end

fun switch_pressed(g: SettingsGeo, top: WindowY, x: SettingsSum, y: DragPos): bool =
    in_rect(x, y, switch_x(g), control_y(g, top), g.switch_w, g.btn_h)

fun slider_pressed(g: SettingsGeo, top: WindowY, x: SettingsSum, y: DragPos): bool =
    in_rect(
        x,
        y,
        g.cx,
        arith_sub(slider_track_y(g, top), SETTINGS_SLIDER_HIT_PAD),
        arith_add(settings_slider_w(g), 1),
        SETTINGS_SLIDER_HIT_H
    )

fun press_step(
    pf: !Ingress | s: &App_record >> _,
    o: Opt,
    step: [d:int | ~1 <= d; d <= 1] int(d)
): void =
    if step = 0 then
        ()
    else let
        val v = opt_get(s.run, o)
        val next = (
            if step > 0 then
                arith_add(v, opt_step_up(o, v))
            else
                arith_sub(v, opt_step_down(o, v))
        ): Int
        (* clamp: a step past an end of the range stops there *)
        val bounded = max(opt_min(o), min(opt_limit(o), next))
    in
        if bounded <> v then
            settings_choose(pf | s, o, bounded)
        else
            ()
    end

fun press_choice(
    pf: !Ingress | s: &App_record >> _,
    g: SettingsGeo,
    o: Opt,
    top: WindowY,
    x: SettingsSum,
    y: DragPos
): void =
    if opt_is_switch(o) then (
        if switch_pressed(g, top, x, y) then
            settings_choose(pf | s, o, if opt_on(s.run, o) then 0 else 1)
        else
            ()
    ) else
        press_step(pf | s, o, step_pressed(g, top, x, y))

(* The view, the split and the sidebar belong to the session. *)
fun topbar_toggle_view(pf: !Ingress | s: &App_record >> _): void = let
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

fun press_sort(pf: !Ingress | s: &App_record >> _, sort: TreeSort): void = let
    val () = apply_tree_sort(s, sort)
in
    save_app_prefs(pf | s)
end

fun press_editor_slider(s: &App_record >> _, g: SettingsGeo, x: SettingsSum): void = let
    val () = s.settings_drag_px := s.fontpx
    val () = s.drag := DragEditorFontSlider
    val () = s.fontpx := settings_slider_px(x, g)
in
    s.btnw := 0
end

fun press_doc_slider(s: &App_record >> _, g: SettingsGeo, x: SettingsSum): void = let
    val () = s.drag := DragDocFontSlider
in
    s.doc_fontpx := settings_slider_px(x, g)
end

(* The press fell inside the item whose top edge is at top. *)
fun press_item(
    pf: !Ingress | s: &App_record >> _,
    g: SettingsGeo,
    it: SetItem,
    top: WindowY,
    x: SettingsSum,
    y: DragPos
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
    | ItemSortRow() => press_sort(pf | s, tree_sort_of_code(it.n))
    | ItemReadMode() =>
        if switch_pressed(g, top, x, y) then
            topbar_toggle_view(pf | s)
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
    | ItemChoice() => press_choice(pf | s, g, it.opt, top, x, y)
    | ItemKeysButton() =>
        if button_pressed(g, top, x, y) then
            config_load_keybindings(pf | s.keymap)
        else
            ()
    | ItemKeyRow() => ()

(* The item under y and its top, counted from item i, at below the top of the content. *)
fun item_under{k,i:nat | i + k <= I32_MAX}{a:int | CONTENT_PLACE(a,k)} .<k>. (
    left: int(k),
    s: &App_record,
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    i: int(i),
    at: llint(a),
    y: DragPos
): Option(@(SetItem, WindowY)) =
    if left = 0 then
        None()
    else let
        val it = settings_item(s, i)
        val h = item_height(f, r, g, it)
        val top = docpx_window(g.cy, at, llint_of_int(s.settings_scroll))
    in
        if y >= top andalso arith_sub(y, h) < top then
            Some(@(it, top))
        else
            item_under(left - 1, s, f, r, g, arith_add(i, 1), at + llint_of_int(h), y)
    end

(* Only the list of the categories is there. *)
fun settings_lists(s: &App_record): bool = is_on(s.narrow) andalso is_off(s.settings_page)

(* Whether a drag from (x, y) moves a slider of the window. *)
fun settings_slider_at(
    s: &App_record,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxPos,
    h: PxSumPos
): bool = let
    val () = font_set_px(f, settings_font_px(s, w, h))
    val g = settings_geo(f, r, w, h)
    val inside = not(settings_lists(s)) andalso y >= g.cy andalso y < arith_add(g.cy, g.ch)
    val under = item_under(settings_count(s), s, f, r, g, 0, 0LL, y)
    val () = font_set_px(f, s.fontpx)
in
    case+ under of
    | None() => false
    | Some(@(it, top)) => (
            case+ it.kind of
            | ItemEditorSize() => inside andalso slider_pressed(g, top, x, y)
            | ItemDocSize() => inside andalso slider_pressed(g, top, x, y)
            | ItemHeading() => false
            | ItemNote() => false
            | ItemVaultPath() => false
            | ItemVaultButton() => false
            | ItemSortRow() => false
            | ItemReadMode() => false
            | ItemSplit() => false
            | ItemSidebar() => false
            | ItemSidebarWidth() => false
            | ItemChoice() => false
            | ItemKeysButton() => false
            | ItemKeyRow() => false
        )
end

(* The row of the left column a place below its top lies in: above the end of the last row. *)
fn nav_row_at{b:nat}{h:pos | b < SETTINGS_TABS * h}(
    below: int(b),
    row_h: int(h)
): SettingsTabIx = let
    prval () = quotient_le{b,h}()
    prval () = quotient_lt{b}{h}{SETTINGS_TABS,SETTINGS_TABS * h}(mul_make{SETTINGS_TABS,h}())
in
    arith_ndiv(below, row_h)
end

(* The category of the left column under (x, y), ~1 when none. *)
fun settings_nav_in_column(
    g: SettingsGeo,
    x: SettingsSum,
    y: DragPos
): [t:int | ~1 <= t; t < SETTINGS_TABS] int(t) = let
    val left = arith_add(g.mx, 8)
    (* how far y is below the column's top *)
    val below = arith_sub(y, g.cy)
    val row_h = g.row_h
in
    if below < 0 then
        arith_neg(1)
    else if below >= arith_mul(row_h, SETTINGS_TABS) then
        arith_neg(1)
    else if x >= left andalso x < arith_add(left, arith_sub(g.nav_w, 16)) then
        nav_row_at(below, row_h)
    else
        arith_neg(1)
end

(* The same in the list of a narrow window, scrolled by at. *)
fun settings_nav_in_list(
    g: SettingsGeo,
    y: DragPos,
    at: WindowH
): [t:int | ~1 <= t; t < SETTINGS_TABS] int(t) = let
    val below = arith_sub(y, g.nav_y)
in
    if below < 0 then
        arith_neg(1)
    else if at >= SETTINGS_TABS * SETTINGS_LIST_ROW then
        arith_neg(1)
    else let
        val down = arith_add(below, at)
    in
        if down >= SETTINGS_TABS * SETTINGS_LIST_ROW then
            arith_neg(1)
        else
            nav_row_at(down, SETTINGS_LIST_ROW)
    end
end

fun settings_nav_at(
    s: &App_record,
    g: SettingsGeo,
    x: SettingsSum,
    y: DragPos
): [t:int | ~1 <= t; t < SETTINGS_TABS] int(t) =
    if g.drop = 0 then
        settings_nav_in_column(g, x, y)
    else if is_on(s.settings_page) then
        arith_neg(1)
    else
        settings_nav_in_list(g, y, s.settings_scroll)

fun settings_select_tab(s: &App_record >> _, i: SettingsTabIx): void = let
    val () = s.settings_tab := settings_tab_at(i)
    val () = s.settings_page := On
in
    s.settings_scroll := 0
end

(* One step out: from a category of a narrow window to the list of them, else the window closes. *)
fun settings_step_out(pf: !Ingress | s: &App_record >> _): void =
    if is_on(s.narrow) andalso is_on(s.settings_page) then
        (s.settings_page := Off; s.settings_scroll := 0)
    else
        settings_close(pf | s)

(* The scroll bar's track: the whole content area, the page the thumb stands for. *)
fun settings_scroll_track(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record
): [t:int | t <= WINDOW_Y_MAX] ScrollTrack(t) = let
    val total = llint_of_int(settings_content_h(f, r, g, s))
in
    @{top = g.cy, track_h = g.ch, total = total, vis = g.ch}
end

(* A press on the scroll bar's column: the thumb is grabbed where it is held, a press beside it
   brings the thumb to the pointer. *)
fun settings_scroll_press(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record >> _,
    y: DragPos
): void = let
    val track = settings_scroll_track(f, r, g, s)
    val p = scrollbar_press(track, llint_of_int(s.settings_scroll), y)
    val () = s.scroll_drag_grab_y := p.grab
in
    case+ p.hit of
    | ScrollOnThumb() => ()
    | ScrollOffThumb() => s.settings_scroll := list_drag(track, y, p.grab)
end

(* A drag of the scroll bar keeps the grab the press took. *)
fun settings_scroll_drag(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record >> _,
    y: DragPos
): void = s.settings_scroll := list_drag(settings_scroll_track(f, r, g, s), y, s.scroll_drag_grab_y)

fun settings_press_content(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    x: SettingsSum,
    y: DragPos
): void =
    if x >= arith_sub(arith_add(g.mx, g.dw), SETTINGS_BAR_W)
        andalso settings_content_h(f, r, g, s) > g.ch
    then let
        val () = s.drag := DragSettingsScroll
    in
        settings_scroll_press(f, r, g, s, y)
    end else if x < arith_sub(g.cx, 9) then
        ()
    else (
        case+ item_under(settings_count(s), s, f, r, g, 0, 0LL, y) of
        | None() => ()
        | Some(@(it, top)) => press_item(pf | s, g, it, top, x, y)
    )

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
    val tab = settings_nav_at(s, g, x, y)
    val () =
        if in_rect(x, y, g.close_x, g.close_y, g.btn_h, g.btn_h) then
            settings_step_out(pf | s)
        else if tab >= 0 then
            settings_select_tab(s, tab)
        else if settings_lists(s) then
            ()
        else if y >= g.cy andalso y < arith_add(g.cy, g.ch) andalso x < arith_add(g.mx, g.dw) then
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
    x: SettingsSum,
    y: DragPos,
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

fun settings_scroll_by(s: &App_record >> _, delta: Px): void =
    (* clamp: scrolling above the top stops there; the drawing bounds the end *)
    s.settings_scroll :=
        max(0, docpx_offset(llint_of_int(s.settings_scroll) + llint_of_int(delta), 0LL))

fun settings_key(pf: !Ingress | s: &App_record >> _, k: !KeyPress): void =
    if key_press_is(k, KeyEscape) then
        settings_step_out(pf | s)
    else
        ()
