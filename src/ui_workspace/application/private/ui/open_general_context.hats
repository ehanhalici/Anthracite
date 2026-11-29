fun open_general_context(s: &App_record >> _, f: !Font, r: !Rend, hit: DownHit): void = let
    val () = place_context(s, hit)
    val is_read = is_view_read(s.viewmode)
    val is_img = not(is_read) andalso is_kind(s.hitk, KImage)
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
    val mw = imin(imax(40, isub(s.last_w, 8)), menu_var_measure_width(f, r, mv))
    val () = s.menuw := mw
    var mx = s.menux
    var my = s.menuy
    val () = menu_clamp_root(mv, mx, my, mw, s.last_w, s.last_h)
    val () = (s.menux := mx; s.menuy := my)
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
        | DownResize() => ()
        | DownSidebar() => open_tree_context(s, f, r, hit)
        | DownTopbar() => ()
        | DownEditor() => open_general_context(s, f, r, hit)

fun begin_explorer_prompt(s: &App_record >> _, kind: PromptKind): void = let
    val () = s.qfocus := Off
    val () = s.editor_focused := Off
in
    begin_prompt(s, kind)
end

fun open_sort_menu(s: &App_record >> _, f: !Font, r: !Rend): void = let
    val () = font_set_px(f, s.fontpx)
    val mw = imin(imax(40, isub(s.last_w, 8)), menu_var_measure_width(f, r, MenuVarSort))
    var mx = explorer_button_x(s, 2)
    var my = isub(doc_top_y_of(s), 2)
    val () = menu_clamp_root(MenuVarSort, mx, my, mw, s.last_w, s.last_h)
    val () = (s.menux := mx; s.menuy := my; s.menuw := mw)
    val () = s.menu := MenuFileTree
    val () = s.menu_var := MenuVarSort
    val () = s.menu_sub := SubNone
    val () = s.menu_tree_idx := ~1
in
    app_fsm_step(s, ActOpenMenu(MenuFileTree))
end

fun explorer_button_down(s: &App_record >> _, f: !Font, r: !Rend, button: ExplorerButton): void =
    case+ button of
    | ExplorerNone() => ()
    | ExplorerNewNote() => begin_explorer_prompt(s, PromptNewFile)
    | ExplorerNewDir() => begin_explorer_prompt(s, PromptNewFolder)
    | ExplorerSort() => open_sort_menu(s, f, r)

(* A left press on one of the file explorer's header buttons. *)
fun explorer_header_down(s: &App_record >> _, f: !Font, r: !Rend, hit: DownHit): void =
    if not(is_btn(hit.button, BtnLeft)) then
        ()
    else
        case+ hit.zone of
        | DownSidebar() => let
                val button = explorer_button_at(s, hit.x, hit.y)
            in
                explorer_button_down(s, f, r, button)
            end
        | DownMenu() => ()
        | DownResize() => ()
        | DownTopbar() => ()
        | DownEditor() => ()

fun transform_down_tabs(
    pf: !Ingress | s: &App_record >> _,
    p: !Plat,
    f: !Font,
    r: !Rend,
    w: int,
    hit: DownHit,
    ts0: Tabs,
    idx: int
): Tabs = let
    var ti: int = ~1
    var close: bool = false
    val tx0 = topbar_tabs_x0(s)
    val mode_bx = topbar_mode_btn_x(w, s.modew)
    val () = handle_down_tab_bar_selection(pf | s, ts0, f, r, hit, tx0, mode_bx, w, ti, close)
    val ts1 = close_clicked_tab_step(pf | s, ts0, ti, toggle_of(close))
    val ts2 = handle_down_sidebar_click(pf | s, f, ts1, hit.mods.ctrl, hit)
    val () = explorer_header_down(s, f, r, hit)
    val ts3 = handle_editor_click(pf | s, f, r, ts2, w, hit, idx, Off, Off)
    val () = handle_down_context_menu_open(s, f, r, hit)
in
    ts3
end

fun on_down_tabs(
    pf: !Ingress | s: &App_record >> _,
    p: !Plat,
    f: !Font,
    r: !Rend,
    w: int,
    hit: DownHit
): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val idx = pane_of(s.focus, s.active, s.righti)
    val ts3 = transform_down_tabs(pf | s, p, f, r, w, hit, ts0, idx)
    val ph = s.tabs
    val () = s.tabs := ts3
    val () = tabs_free(ph)
in
    save_app_session(pf | s)
end

fun side_split_hit(s: &App_record, button: Btn, x: int, y: int): bool =
    is_btn(button, BtnLeft) andalso side_grab_hit(s, x, y)

fun begin_side_split(s: &App_record >> _, x: int, y: int): void = let
    val () = s.drag := DragSplit
    val () = s.dragi := ~1
    val () = s.downx := x
    val () = app_fsm_step(s, ActStartSplitDrag(x))
in
    s.downy := y
end

fun down_zone(s: &App_record, button: Btn, x: int, y: int, sidew: int): DownZone =
    if not(is_menu_none(s.menu)) then
        DownMenu
    else if side_split_hit(s, button, x, y) then
        DownResize
    else if ilt(y, s.tb_h) then
        DownTopbar
    else if igt(sidew, 0) andalso ilt(x, sidew) then
        DownSidebar
    else
        DownEditor

fun down_hit(s: &App_record, b: Pointer): DownHit = let
    val x = b.x
    val y = b.y
    val sidew = if not(is_side_none(s.side)) then s.sidew else 0
    val button = b.btn
    val item = idiv(isub(y, s.menuy), UI_MENU_ITEM_HEIGHT)
    val mw = if igt(s.menuw, 0) then s.menuw else UI_MENU_WIDTH
    val inside = ige(x, s.menux) andalso ilt(x, iadd(s.menux, mw)) andalso ige(y, s.menuy)
in
    @{
        x = x,
        y = y,
        sidew = sidew,
        button = button,
        mods = b.mods,
        zone = down_zone(s, button, x, y, sidew),
        inside = toggle_of(inside),
        item = item
    }
end

fun dispatch_menu_down(
    pf: !Ingress | s: &App_record >> _,
    p: !Plat,
    f: !Font,
    r: !Rend,
    hit: DownHit
): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val idx = pane_of(s.focus, s.active, s.righti)
    var keep_open: bool = false
    val ts1 = handle_menu_click_v2(pf | s, p, f, r, ts0, idx, hit.x, hit.y, keep_open)
    val ph = s.tabs
    val () = s.tabs := ts1
    val () = tabs_free(ph)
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

fun dispatch_topbar_down(
    pf: !Ingress | s: &App_record >> _,
    p: !Plat,
    f: !Font,
    r: !Rend,
    w: int,
    hit: DownHit
): void = let
    val () = handle_topbar_action(pf | s, w, hit.x)
in
    on_down_tabs(pf | s, p, f, r, w, hit)
end

fun dispatch_down_hit(
    pf: !Ingress | s: &App_record >> _,
    p: !Plat,
    f: !Font,
    r: !Rend,
    w: int,
    hit: DownHit
): void = let
    val () = font_set_px(f, s.fontpx)
in
    case+ hit.zone of
    | DownResize() => begin_side_split(s, hit.x, hit.y)
    | DownMenu() => dispatch_menu_down(pf | s, p, f, r, hit)
    | DownTopbar() => dispatch_topbar_down(pf | s, p, f, r, w, hit)
    | DownSidebar() => on_down_tabs(pf | s, p, f, r, w, hit)
    | DownEditor() => on_down_tabs(pf | s, p, f, r, w, hit)
end

fun click_on_rename_row(s: &App_record, x: int, y: int): bool =
    is_prompt_rename(s.prompt)
        andalso is_side_files(s.side)
        andalso ilt(x, s.sidew)
        andalso ige(y, tree_top_y_of(s))
        andalso ige(s.sel, 0)
        andalso ieq(tree_source_at_y(s, y), s.sel)

fun on_down_panes(
    pf: !Ingress | s: &App_record >> _,
    p: !Plat,
    f: !Font,
    r: !Rend,
    b: Pointer,
    w: int
): void = let
    val hit = down_hit(s, b)
in
    if click_on_rename_row(s, hit.x, hit.y) andalso is_btn(hit.button, BtnLeft) then
        ()
    else let
        val () =
            if is_prompt_rename(s.prompt) then
                prompt_reset(s)
            else
                ()
        val () = name_tip_dismiss(s)
        val () = s.downx := hit.x
        val () = s.downy := hit.y
    in
        dispatch_down_hit(pf | s, p, f, r, w, hit)
    end
end

fun on_down(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    b: Pointer,
    w: int,
    h: int
): void =
    case+ a of
    | @APP(s) =>
        if merge_is_open(s) then let
            val () =
                if is_btn(b.btn, BtnLeft) then
                    merge_press(pf | s, f, r, b.x, b.y, w, h)
                else
                    ()
        in
            fold@(a)
        end else if is_on(s.settings_open) then let
            val () = s.last_w := w
            val () = s.last_h := h
            val () =
                if is_btn(b.btn, BtnLeft) then
                    settings_press(pf | s, f, r, b.x, b.y, w, h)
                else
                    ()
        in
            fold@(a)
        end else if is_on(s.vault_select) then let
            val () = handle_vault_select_click(pf | s, f, r, b.x, b.y, w, h)
        in
            fold@(a)
        end else let
            val () = s.last_w := w
            val () = s.last_h := h
            val () = cache_clear_embed_selection(s.cache)
            val () = on_down_panes(pf | s, p, f, r, b, w)
        in
            fold@(a)
        end

fun resize_side(s: &App_record >> _, x: int, w: int): void = let
    val max_width = imax(UI_SIDEBAR_MIN_WIDTH, imin(idiv(w, 2), isub(w, 260)))
in
    s.sidew := imax(UI_SIDEBAR_MIN_WIDTH, imin(max_width, x))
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
fun tab_pane_move_in{c:nat}(b: !BufN(c), from_i: int, to_i: int): void = let
    val [l:int] l = bufn_len(b)
    val [f:int] f = airlock_int(from_i)
    val [t:int] t = airlock_int(to_i)
in
    if f >= 0 then (
        if f < l then (
            if t >= 0 then (
                if t < l then (
                    if f < t then let
                        val p = bufn_get(b, f)
                        val () = tab_pane_shift_down(b, f, t - f)
                    in
                        bufn_set(b, t, p)
                    end else if t < f then let
                        val p = bufn_get(b, f)
                        val () = tab_pane_shift_r(b, f, f - t)
                    in
                        bufn_set(b, t, p)
                    end else
                        ()
                ) else
                    ()
            ) else
                ()
        ) else
            ()
    ) else
        ()
end

fun tab_pane_move(b: &Buf >> _, from_i: int, to_i: int): void = let
    val () = buf_index_var(b)
    val () = tab_pane_move_in(b, from_i, to_i)
in
    buf_unindex_var(b)
end

fun reorder_index(idx: int, from_i: int, to_i: int): int =
    if ieq(idx, from_i) then
        to_i
    else if from_i < to_i then (
        if idx > from_i andalso idx <= to_i then
            isub(idx, 1)
        else
            idx
    ) else (
        if idx >= to_i andalso idx < from_i then
            iadd(idx, 1)
        else
            idx
    )

fun app_reorder_tab(pf: !Ingress | s: &App_record >> _, from_i: int, to_i: int): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts2 = tabs_move(ts, from_i, to_i)
    val ph = s.tabs
    val () = s.tabs := ts2
    val () = tabs_free(ph)
    val () = tab_pane_move(s.tab_pane, from_i, to_i)
    val () = app_move_tab_hist(s, from_i, to_i)
    val () = s.active := reorder_index(s.active, from_i, to_i)
    val () = s.righti := reorder_index(s.righti, from_i, to_i)
    val () = s.dragi := to_i
in
    save_app_session(pf | s)
end
