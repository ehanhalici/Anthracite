fun open_general_context(s: &App_record >> _, f: !Font, r: !Rend, hit: DownHit): void = let
    val () = place_context(s, hit)
    val is_read = is_view_read(s.viewmode)
    val is_img = not(is_read) andalso point_is_image(s.press_on)
    (* the image's menu acts on the image under the press *)
    val () = if is_img then s.hiti := s.press_on.node else ()
    val m = (if is_img then MenuImage else MenuText)
    val mv = (
        if is_read then
            MenuVarReadText
        else if is_img then
            MenuVarImage
        else
            MenuVarEditText
    ): MenuVariant
    val () = font_set_px(f, s.fontpx)
    val mw = menu_fit_width(s.last_w, menu_var_measure_width(f, r, mv))
    val () = s.menuw := mw
    var mx: Px = s.menux
    var my: PxSum = s.menuy
    val () = menu_clamp_root(mv, mx, my, mw, s.last_w, s.last_h, menu_rows_of(s))
    val () = (s.menux := mx; s.menuy := my)
    val () = s.sheet_at := 0
    val () = s.menu := m
    val () = s.menu_var := mv
    val () = s.menu_sub := SubNone
in
    app_fsm_step(s, ActOpenMenu(m))
end

fun handle_down_context_menu_open(s: &App_record >> _, f: !Font, r: !Rend, hit: DownHit): void =
    if not(is_btn(hit.button, BtnRight)) then
        ()
    else
        case+ hit.zone of
        | DownMenu() => ()
        | DownName() => ()
        | DownTabList() => ()
        | DownBottom() => ()
        | DownResize() => ()
        | DownSidebar() => open_tree_context(s, f, r, hit)
        | DownTopbar() => ()
        | DownEditor() => open_general_context(s, f, r, hit)

fun open_sort_menu(s: &App_record >> _, f: !Font, r: !Rend): void = let
    val () = font_set_px(f, s.fontpx)
    val mw = menu_fit_width(s.last_w, menu_var_measure_width(f, r, MenuVarSort))
    var mx: Px = explorer_button_x(s, 2)
    var my: PxSum = arith_sub(doc_top_y_of(s), 2)
    val () = menu_clamp_root(MenuVarSort, mx, my, mw, s.last_w, s.last_h, menu_rows_of(s))
    val () = (s.menux := mx; s.menuy := my; s.menuw := mw)
    val () = s.sheet_at := 0
    val () = s.menu := MenuFileTree
    val () = s.menu_var := MenuVarSort
    val () = s.menu_sub := SubNone
    val () = s.menu_tree_idx := ~1
in
    app_fsm_step(s, ActOpenMenu(MenuFileTree))
end

(* A left press on the file explorer's header: a new note or folder button opens its prompt
   here; the sort button's menu is placed at its measured width, so it is left to the renderer
   (PressSidebarSort). Any other press leaves the sidebar's measured rest alone. *)
fun explorer_header_press(s: &App_record >> _, hit: DownHit): PressRest =
    if not(is_btn(hit.button, BtnLeft)) then
        PressSidebar
    else
        case+ explorer_button_at(s, hit.x, hit.y) of
        | ExplorerNone() => PressSidebar
        | ExplorerNewNote() => (begin_explorer_prompt(s, PromptNewFile); PressSidebar)
        | ExplorerNewDir() => (begin_explorer_prompt(s, PromptNewFolder); PressSidebar)
        | ExplorerSort() => PressSidebarSort

(* A press on the top bar or in the editor, with the renderer: the tab bar's hit test, a tab's
   close button, the editor's click (its hit tests measure the note's rows and title) and the
   editor's context menu; then the session is saved. The sidebar's and the explorer's steps of
   a press do nothing outside the sidebar, so they are not taken here. *)
fun on_down_tabs(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    w: PxPos,
    hit: DownHit
): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val idx = pane_of(s.focus, s.active, s.righti)
    (* the tab under the press, ~1 when there is none (tab_hit_run) *)
    var ti: intGte(~1) = ~1
    var close: bool = false
    val tx0 = topbar_tabs_x0(s)
    val mode_bx = topbar_mode_btn_x(w, s.modew)
    val () = handle_down_tab_bar_selection(pf | s, ts0, hit, tx0, mode_bx, w, ti, close)
    val ts1 = (
        if close then
            tab_close_at(pf | s, ts0, ti)
        else
            ts0
    ): Tabs
    val ts2 = handle_editor_click(pf | s, f, r, ts1, w, hit, idx, Off, Off)
    val () = handle_down_context_menu_open(s, f, r, hit)
    val ph = s.tabs
    val () = s.tabs := ts2
    val () = pending_work_publish(tabs_free(ph))
in
    save_app_session(pf | s)
end

(* A press in the sidebar without the renderer: a tree row, a search result, a scroll bar, the
   explorer's buttons. The tab bar's step finds no tab outside the top bar, so no tab closes and
   it is not taken. What follows needs the renderer (press_sidebar_measured). *)
fun press_sidebar(pf: !Ingress | s: &App_record >> _, f: !Font, hit: DownHit): PressRest = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts1 = handle_down_sidebar_click(pf | s, ts0, hit)
    val rest = explorer_header_press(s, hit)
    val ph = s.tabs
    val () = s.tabs := ts1
    val () = pending_work_publish(tabs_free(ph))
in
    rest
end

(* The rest of a press in the sidebar, in the order of the press: the sort menu (sort), the
   editor's step, which outside the editor only measures the document's top again and forgets
   the last click, and the tree's context menu after a right press; then the session is saved.
   The tab index reaches only the editor's image delete and clear steps, both Off from a press,
   so it is taken again here. *)
fun press_sidebar_measured(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    w: PxPos,
    hit: DownHit,
    sort: Toggle
): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val idx = pane_of(s.focus, s.active, s.righti)
    val () =
        if is_on(sort) then
            open_sort_menu(s, f, r)
        else
            ()
    val ts1 = handle_editor_click(pf | s, f, r, ts0, w, hit, idx, Off, Off)
    val () = handle_down_context_menu_open(s, f, r, hit)
    val ph = s.tabs
    val () = s.tabs := ts1
    val () = pending_work_publish(tabs_free(ph))
in
    save_app_session(pf | s)
end

fun side_split_hit(s: &App_record, button: Btn, x: Place, y: Place): bool =
    is_btn(button, BtnLeft) andalso side_grab_hit(s, x, y)

fun begin_side_split(s: &App_record >> _, x: Px, y: Px): void = let
    val () = s.drag := DragSplit
    val () = s.dragi := ~1
    val () = s.downx := x
    val () = app_fsm_step(s, ActStartSplitDrag())
in
    s.downy := y
end

fun down_zone(s: &App_record, button: Btn, x: Px, y: Px): DownZone =
    if not(is_menu_none(s.menu)) then
        DownMenu
    else if side_split_hit(s, button, x, y) then
        DownResize
    else
        case+ narrow_zone(s, y) of
        | ~Some_vt(zone) => zone
        | ~None_vt() =>
            if y < s.tb_h then
                DownTopbar
            else if x < side_reach(s) then
                DownSidebar
            else
                DownEditor

fun down_hit(s: &App_record, b: Pointer): DownHit = let
    val x = b.x
    val y = b.y
    val sidew = side_open_w(s)
    val button = b.btn
in
    @{
        x = x,
        y = y,
        sidew = sidew,
        button = button,
        mods = b.mods,
        zone = down_zone(s, button, x, y)
    }
end

(* A press while a context menu is open, with the renderer (a submenu is placed at its measured
   width): the menu's action, then the menu closes unless a submenu opened. *)
fun dispatch_menu_down(
    pf: !Ingress | s: &App_record >> _,
    fx: &MouseEffects >> _,
    f: !Font,
    r: !Rend,
    hit: DownHit
): void = let
    (* before the action, which may ask for the caret in sight *)
    val () = sheet_leaves_note(s)
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val idx = pane_of(s.focus, s.active, s.righti)
    var keep_open: bool = false
    val ts1 = (
        if is_on(s.narrow) then
            sheet_pressed(pf | s, fx, ts0, idx, hit.x, hit.y, keep_open)
        else
            handle_menu_click_v2(pf | s, fx, f, r, ts0, idx, hit.x, hit.y, keep_open)
    ): Tabs
    val ph = s.tabs
    val () = s.tabs := ts1
    val () = pending_work_publish(tabs_free(ph))
    val () =
        if not(keep_open) then (
            s.menu := MenuNone;
            s.menu_sub := SubNone;
            s.menu_tree_idx := ~1;
            app_fsm_step(s, ActDismissMenu())
        ) else
            ()
    val () = (s.drag := DragNone; s.downx := ~1; s.downy := ~1)
in
    save_app_session(pf | s)
end

(* The zone's part of a press that needs no renderer; the rest names what does. The top bar's
   buttons come before its tab bar, as before. *)
fun press_zone(pf: !Ingress | s: &App_record >> _, f: !Font, w: PxPos, hit: DownHit): PressRest =
    case+ hit.zone of
    | DownResize() => (begin_side_split(s, hit.x, hit.y); PressDone)
    | DownMenu() => PressMenu
    | DownName() => (s.name_open := Off; press_over(s); PressDone)
    | DownTabList() => (list_pressed(pf | s, hit); press_over(s); PressDone)
    | DownBottom() => (bottom_pressed(pf | s, hit); press_over(s); PressDone)
    | DownTopbar() =>
        if is_on(s.narrow) then let
            val rest = narrow_top_pressed(pf | s, hit)
            val () = press_over(s)
        in
            rest
        end else (
            handle_topbar_action(pf | s, w, hit.x);
            press_strip_arrows(s, w, hit);
            PressTabs
        )
    | DownSidebar() => press_sidebar(pf | s, f, hit)
    | DownEditor() => PressTabs

fun click_on_rename_row(s: &App_record, x: Px, y: DragPos): bool =
    is_prompt_rename(s.prompt)
        andalso is_side_files(s.side)
        andalso x < s.sidew
        andalso y >= tree_top_y_of(s)
        andalso s.sel >= 0
        andalso tree_source_at_y(s, y) = s.sel

(* A press with no dialog open: the window size is kept, an embed's selection ends, the hit is
   read (press_hit); a left press on the rename field's own row leaves the field as it is, any
   other press closes the rename field and the name tip before its zone takes it. *)
fun press_panes(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    b: Pointer,
    w: PxPos,
    h: PxPos
): PressRest = let
    val () = s.last_w := w
    val () = s.last_h := h
    val () = cache_clear_embed_selection(s.cache)
    val hit = down_hit(s, b)
    val () = s.press_hit := hit
in
    if click_on_rename_row(s, hit.x, hit.y) andalso is_btn(hit.button, BtnLeft) then
        PressDone
    else let
        val () =
            if is_prompt_rename(s.prompt) then
                prompt_reset(s)
            else
                ()
        val () = name_tip_dismiss(s)
        val () = s.downx := hit.x
        val () = s.downy := hit.y
        val () = font_set_px(f, s.fontpx)
    in
        press_zone(pf | s, f, w, hit)
    end
end

(* After a press the line editor's selection has ended and its caret is at the end: the click
   may have moved the focus to another field (placing the caret with the pointer is not
   supported). It is the press's last step: app_press takes it when nothing is left, the rest
   (app_press_rest) otherwise. *)
fun press_is_done(rest: PressRest): bool =
    case+ rest of
    | PressDone() => true
    | PressDialog() => false
    | PressMenu() => false
    | PressTabs() => false
    | PressSidebar() => false
    | PressSidebarSort() => false

implement app_press(pf | a, f, b, w, h) =
    case+ a of
    | @APP(s) => let
            (* The merge, settings and vault windows measure their geometry: a press on one is
               all rest. *)
            val rest = (
                case+ app_modal(s) of
                | ModalNone() => press_panes(pf | s, f, b, w, h)
                | ModalMerge() => PressDialog
                | ModalSettings() => PressDialog
                | ModalVault() => PressDialog
            )
            val () =
                if press_is_done(rest) then
                    line_selection_reset(s)
                else
                    ()
        in
            fold@(a);
            rest
        end

(* The open dialog's press: app_press left it because a modal window is open. *)
fun press_dialog_measured(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    b: Pointer,
    w: PxPos,
    h: PxPos
): void =
    case+ app_modal(s) of
    | ModalMerge() =>
        if is_btn(b.btn, BtnLeft) then
            merge_press(pf | s, f, r, b.x, b.y, w, h)
        else
            ()
    | ModalSettings() => let
            val () = s.last_w := w
            val () = s.last_h := h
        in
            if is_btn(b.btn, BtnLeft) then
                settings_press(pf | s, f, r, b.x, b.y, w, h)
            else
                ()
        end
    | ModalVault() => handle_vault_select_click(pf | s, f, r, b.x, b.y, w, h)
    | ModalNone() => ()

fun press_rest_step(
    pf: !Ingress | s: &App_record >> _,
    fx: &MouseEffects >> _,
    f: !Font,
    r: !Rend,
    b: Pointer,
    w: PxPos,
    h: PxPos,
    rest: PressRest
): void =
    case+ rest of
    | PressDone() => ()
    | PressDialog() => press_dialog_measured(pf | s, f, r, b, w, h)
    | PressMenu() => dispatch_menu_down(pf | s, fx, f, r, s.press_hit)
    | PressTabs() => on_down_tabs(pf | s, f, r, w, s.press_hit)
    | PressSidebar() => press_sidebar_measured(pf | s, f, r, w, s.press_hit, Off)
    | PressSidebarSort() => press_sidebar_measured(pf | s, f, r, w, s.press_hit, On)

(* What app_press left, with the renderer, then the line editor's selection when anything was
   left; what it asks of the platform comes back for app_event. *)
fun app_press_rest(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    b: Pointer,
    w: PxPos,
    h: PxPos,
    rest: PressRest
): MouseEffects =
    case+ a of
    | @APP(s) => let
            var fx: MouseEffects = mouse_effects_none()
            val () = press_rest_step(pf | s, fx, f, r, b, w, h, rest)
            val () =
                if press_is_done(rest) then
                    ()
                else
                    line_selection_reset(s)
        in
            fold@(a);
            fx
        end

fun resize_side(s: &App_record >> _, x: Px, w: PxPos): void = let
    val max_width = max(UI_SIDEBAR_MIN_WIDTH, min(arith_ndiv(w, 2), arith_sub(w, 260)))
in
    s.sidew := max(UI_SIDEBAR_MIN_WIDTH, min(max_width, x))
end

(* b[cur] := b[cur - 1] for `left` positions, downward; left <= cur and cur < c prove both accesses. *)
fun tab_pane_shift_r{c,k,cur:nat | k <= cur; cur < c} .<k>. (
    b: !BufN(c),
    cur: int(cur),
    left: int(k)
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(b, cur, bufn_get(b, cur - 1))
    in
        tab_pane_shift_r(b, cur - 1, left - 1)
    end

(* Moves the pane entry of tab from_i to to_i, shifting the entries between. *)
fun tab_pane_move_in{c:nat | c <= SZ_MAX}(b: !BufN(c), from_i: TabIx, to_i: TabIx): void = let
    val len = bufn_len(b)
in
    if from_i < 0 then
        ()
    else if from_i >= len then
        ()
    else if to_i < 0 then
        ()
    else if to_i >= len then
        ()
    else if from_i = to_i then
        ()
    else let
        val moved = bufn_get(b, from_i)
        val () =
            if from_i < to_i then
                tab_pane_shift_down(b, from_i, to_i - from_i)
            else
                tab_pane_shift_r(b, from_i, from_i - to_i)
    in
        bufn_set(b, to_i, moved)
    end
end

fun tab_pane_move(b: &Buf >> _, from_i: TabIx, to_i: TabIx): void = let
    val () = buf_index_var(b)
    val () = tab_pane_move_in(b, from_i, to_i)
in
    buf_unindex_var(b)
end

(* Where tab idx is after the tab at from_i went to to_i. *)
fun reorder_index(idx: TabIx, from_i: TabIx, to_i: Nat): TabIx =
    if idx = from_i then
        to_i
    else if from_i < idx then
        (if idx <= to_i then idx - 1 else idx)
    else if to_i <= idx then let
        (* idx + 1, reached from from_i: no step here leaves the int range *)
        val gap = from_i - idx
    in
        from_i - (gap - 1)
    end else
        idx

fun app_reorder_tab(pf: !Ingress | s: &App_record >> _, from_i: TabIx, to_i: Nat): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts2 = tabs_move(ts, from_i, to_i)
    val ph = s.tabs
    val () = s.tabs := ts2
    val () = pending_work_publish(tabs_free(ph))
    val () = tab_pane_move(s.tab_pane, from_i, to_i)
    val () = app_move_tab_hist(s, from_i, to_i)
    val () = s.active := reorder_index(s.active, from_i, to_i)
    val () = s.righti := reorder_index(s.righti, from_i, to_i)
    val () = s.dragi := to_i
in
    save_app_session(pf | s)
end
