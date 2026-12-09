fun down_menu_clip{n:nat}(
    pf: !Ingress | s: &App_record >> _,
    p: !Plat,
    ts0: !TabList(n),
    idx: int,
    cut: Toggle,
    copy: Toggle,
    imgcopy: Toggle,
    paste: Toggle,
    imgrev: Toggle
): void = let
    val () = copy_if(ts0, idx, s.clip, toggle_of(is_on(cut) orelse is_on(copy)))
    val fallback = is_on(copy) andalso ieq(buf_len(s.clip), 0) andalso ige(s.hiti, 0)
    val () =
        if fallback then
            copy_fallback_node_walk(ts0, idx, s.hiti, s.clip)
        else
            ()
    val () = clip_image(pf | ts0, idx, s.hiti, s.vault, s.clip, imgcopy)
    val own = is_on(cut) orelse is_on(copy) orelse is_on(imgcopy)
    val () = if own then plat_own(p, false) else ()
    val () = if own then plat_own(p, true) else ()
    val () =
        if is_on(paste) then let
            val () = s.paste := On
        in
            plat_paste(p, false)
        end else
            ()
    val () = if is_on(imgrev) then s.side := SideFiles else ()
in
end

(* b[i] := b[i + 1] for `left` positions; i + left + 1 <= c proves both accesses. *)
fun tab_pane_shift_down{c,k,i:nat | i + k + 1 <= c} .<k>. (
    b: !BufN(c),
    i: int(i),
    left: int(k)
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(b, i, bufn_get(b, i + 1))
    in
        tab_pane_shift_down(b, i + 1, left - 1)
    end

(* The shifted range [i, len) lies inside the table: bufn_len is bounded by the
   capacity (a static index). *)
fun tab_pane_shift_span{c,a:nat}(b: !BufN(c), a: int(a)): void = let
    val [l:int] l = bufn_len(b)
in
    if a < l - 1 then
        tab_pane_shift_down(b, a, l - 1 - a)
    else
        ()
end

fun tab_pane_del_at(b: &Buf >> _, ti: int): void = let
    val n = buf_len(b)
    val t = tab_ix(ti)
in
    if t < 0 then
        ()
    else if t >= n then
        ()
    else let
        val () = buf_index_var(b)
        val () = tab_pane_shift_span(b, t)
        val () = buf_unindex_var(b)
        val () = buf_truncate(b, n - 1)
    in
    end
end

fun down_menu_close(pf: !Ingress | s: &App_record >> _, ts2: !Tabs, ti: int): void = let
    val () = tab_pane_del_at(s.tab_pane, ti)
    val () = app_drop_tab_hist(s, ti)
    val n = tabs_len(ts2)
    val () =
        if ilt(s.active, 0) orelse ige(s.active, n) then
            s.active := 0
        else
            ()
    val () =
        if ilt(s.righti, 0) orelse ige(s.righti, n) then
            s.righti := 0
        else
            ()
    val () = validate_panes_len(s, n)
in
    save_app_session(pf | s)
end

fun close_clicked_tab_step(
    pf: !Ingress | s: &App_record >> _,
    ts0: Tabs,
    ti: int,
    close: Toggle
): Tabs = let
    val () =
        if is_on(close) then
            app_name_untitled(pf | ts0, ti, s.vault, false)
        else
            ()
    val ts2 = tab_keep_one(ingress_clock(pf | ), drop_if(pf | ts0, ti, close, s.closed), close)
    val () =
        if is_on(close) then
            down_menu_close(pf | s, ts2, ti)
        else
            ()
    val () = if is_on(close) then trim_closed(s) else ()
in
    ts2
end

fun down_select_tree_row(s: &App_record >> _, row: int, valid_row: Toggle): void = let
    val () = s.sel := (if is_on(valid_row) then row else ~1)
    val () = s.drag := DragNone
    val () = s.tree_drag_pending := valid_row
    val () = s.dragi := (if is_on(valid_row) then row else ~1)
in
end

fun down_select_nothing(s: &App_record >> _): void = let
    val () = s.drag := DragNone
    val () = s.tree_drag_pending := Off
in
    s.dragi := ~1
end

fun tree_open_existing(pf: !Ingress | s: &App_record >> _, ts: Tabs, existing: int): Tabs = let
    val pane = tab_pane_at(s.tab_pane, existing)
    val () =
        if ieq(pane, 1) then (
            s.righti := existing;
            s.focus := On;
            s.cursor_pane := 1
        ) else (
            s.active := existing;
            s.focus := Off;
            s.cursor_pane := 0
        )
    val () = sync_open_dirs_from_tree(s)
    val () = sync_tab_pane(s.tab_pane, tabs_len(ts), s.split, s.righti)
    val side_open = (if is_side_none(s.side) then 0 else 1)
    val () = save_session_impl(
        pf | s.vault,
        s.font_path,
        s.fontpx,
        s.doc_fontpx,
        s.viewmode,
        s.split,
        s.active,
        s.righti,
        side_open,
        s.sidew,
        s.tab_pane,
        s.open_dirs,
        ts
    )
in
    ts
end

fun push_replaced_step(
    s: &App_record >> _,
    target: int,
    old_p: !Buf,
    old_sc: int,
    old_c: int,
    new_p: !Buf
): void = let
    val nlen = buf_len(new_p)
    val changed =
        igt(nlen, 0) andalso ine(c_strcmp(buffer_c_string(old_p), buffer_c_string(new_p)), 0)
in
    if changed then let
        val hl = app_take_tab_hists(s)
    in
        app_put_tab_hists(s, tab_hist_push(hl, target, old_p, old_sc, old_c, new_p, 0, 0))
    end else
        ()
end

(* target: the replaced tab, ~1 when a new tab was opened (nothing replaced). *)
fun push_replaced_history{k:int | ~1 <= k}(
    s: &App_record >> _,
    ts: !Tabs,
    target: int(k),
    old_p: !Buf,
    old_sc: int,
    old_c: int
): void =
    if target >= 0 then let
        var new_p = buf_make(256)
        val () = tabs_get_path(ts, target, new_p)
        val () = push_replaced_step(s, target, old_p, old_sc, old_c, new_p)
    in
        buf_free(new_p)
    end else
        ()

fun preview_focus_pane(s: &App_record >> _, act: int): void = let
    val pane = tab_pane_at(s.tab_pane, act)
    val () =
        if ieq(pane, 1) then
            (s.righti := act; s.focus := On)
        else
            (s.active := act; s.focus := Off)
in
end

fun capture_old_preview{k:int | ~1 <= k}(
    s: &App_record >> _,
    ts: !Tabs,
    target: int(k),
    old_p: &Buf >> Buf,
    old_sc: &int >> _,
    old_c: &int >> _
): void =
    if target >= 0 then let
        val () = app_sync_tab_hists(s, ts)
        val () = tabs_get_path(ts, target, old_p)
        val () = old_sc := tabs_get_scroll(ts, target)
        val () = old_c := tabs_caret(ts, target)
    in
    end else
        buffer_clear(old_p)

fun finish_tree_open_session(pf: !Ingress | s: &App_record >> _, res: !Tabs, act: int): void = let
    val () = app_sync_tab_hists(s, res)
    val () = sync_open_dirs_from_tree(s)
    val () = sync_tab_pane(s.tab_pane, tabs_len(res), s.split, s.righti)
    val () = preview_focus_pane(s, act)
    val side_open = (if is_side_none(s.side) then 0 else 1)
in
    save_session_impl(
        pf | s.vault,
        s.font_path,
        s.fontpx,
        s.doc_fontpx,
        s.viewmode,
        s.split,
        s.active,
        s.righti,
        side_open,
        s.sidew,
        s.tab_pane,
        s.open_dirs,
        res
    )
end

fun tree_open_replace_active(pf: !Ingress | s: &App_record >> _, ts: Tabs, path: Buf): Tabs = let
    val n = tabs_len(ts)
    val t = tab_ix(pane_of(s.focus, s.active, s.righti))
    (* the tab replaced: the focused one when it is a tab, else ~1 (a new tab) *)
    val target = (if t < n then t else ~1): [k:int | ~1 <= k] int(k)
    var old_p: Buf = buf_make(256)
    var old_sc: int = 0;
    var old_c: int = 0
    val () = capture_old_preview(s, ts, target, old_p, old_sc, old_c)
    val res = app_open_note_at(pf | s.notice, ts, target, path)
    val res_len = tabs_len(res)
    val act = if target >= 0 then target else isub(res_len, 1)
    val () = push_replaced_history(s, res, target, old_p, old_sc, old_c)
    val () = buf_free(old_p)
    val () = finish_tree_open_session(pf | s, res, act)
in
    res
end

fun tree_open_new_tab(pf: !Ingress | s: &App_record >> _, ts: Tabs, path: Buf): Tabs = let
    val origin_pane =
        if is_on(s.split) andalso is_on(s.focus) then
            1
        else
            0
    val res = app_tabs_open_kept(pf | ts, path, s.closed)
    val () = app_sync_tab_hists(s, res)
    val n = tabs_len(res)
    val act = isub(n, 1)
    val () = sync_tab_pane(s.tab_pane, n, s.split, s.righti)
    val () = tab_pane_put(s.tab_pane, act, origin_pane)
    val () =
        if ieq(origin_pane, 1) andalso is_on(s.split) then (
            s.righti := act;
            s.focus := On;
            s.cursor_pane := 1
        ) else (
            s.active := act;
            s.focus := Off;
            s.cursor_pane := 0
        )
    val () = sync_open_dirs_from_tree(s)
    val side_open = (if is_side_none(s.side) then 0 else 1)
    val () = save_session_impl(
        pf | s.vault,
        s.font_path,
        s.fontpx,
        s.doc_fontpx,
        s.viewmode,
        s.split,
        s.active,
        s.righti,
        side_open,
        s.sidew,
        s.tab_pane,
        s.open_dirs,
        res
    )
in
    res
end

(* A file row clicked: with ctrl in a new tab, else in the tab it is open in or the active one. *)
fun tree_open_file(pf: !Ingress | s: &App_record >> _, ts: Tabs, row: int, mods: Mods): Tabs = let
    var cur = buf_make(TREE_OPEN_FILE_CUR_INITIAL_BYTES)
    val () = row_path(s.tree, s.tmeta, row, cur)
in
    if mods.ctrl then
        tree_open_new_tab(pf | s, ts, cur)
    else let
        val existing = tabs_find_path(ts, cur)
    in
        if ige(existing, 0) then let
            val () = buf_free(cur)
        in
            tree_open_existing(pf | s, ts, existing)
        end else
            tree_open_replace_active(pf | s, ts, cur)
    end
end

fun handle_tree_click(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    mods: Mods,
    x: int,
    y: int
): Tabs = let
    val () = s.editor_focused := Off
    val row = tree_source_at_y(s, y)
    val valid_row = ige(row, 0) andalso ilt(row, s.tn)
    val on_expander = valid_row andalso tree_expander_hit(s, row, x)
    val is_file =
        valid_row andalso not(on_expander) andalso is_dir_mark(meta_dir(s.tmeta, row), DirNo)
    val () = down_select_tree_row(s, row, toggle_of(valid_row))
    val () =
        if on_expander then
            tree_toggle_source(pf | s, row)
        else
            ()
in
    if is_file then
        tree_open_file(pf | s, ts, row, mods)
    else
        ts
end

fun search_result_click(pf: !Ingress | s: &App_record >> _, ts: Tabs, row: int, x: int): Tabs =
    if ilt(row, 0) orelse ige(row, s.hn) then
        ts
    else if search_row_is_header(s.hmeta, row) then (
        if ilt(x, iadd(SEARCH_LEFT_PIXELS, 20)) then let
            val toggled = search_toggle_group(s.hmeta, s.ixq, row)
            val () =
                if toggled then
                    ()
                else
                    println!("event=search_toggle_group status=failed reason=not_a_group_header")
        in
            ts
        end else let
            val () = s.qfocus := Off
        in
            open_hit(pf | s, ts, row, On)
        end
    ) else let
        val () = s.qfocus := Off
    in
        open_hit(pf | s, ts, row, On)
    end

fun handle_search_click(pf: !Ingress | s: &App_record >> _, ts: Tabs, x: int, y: int): Tabs = let
    val () = s.editor_focused := Off
    val scope = search_scope_hit(s.search_layout, x, y)
    val on_bar =
        search_overflows(s)
            andalso ige(y, s.search_layout.resultsTop)
            andalso ige(x, isub(s.sidew, UI_SCROLLBAR_HIT_WIDTH))
in
    if on_bar then
        (begin_search_scroll_drag(s, y); ts)
    else if ige(scope, 0) then let
        val () = s.qfocus := On
        val () =
            if ine(s.scope, scope) then
                (s.scope := scope; run_query_refresh(pf | s))
            else
                ()
    in
        ts
    end else if ige(y, s.search_layout.queryTop)
        andalso ilt(y, iadd(s.search_layout.queryTop, s.search_layout.queryHeight))
    then
        (s.qfocus := On; ts)
    else let
        val visible = search_visible_hit(s.search_layout, y, s.hscroll)
        val row = search_source_row(s.hmeta, s.ixq, visible)
    in
        search_result_click(pf | s, ts, row, x)
    end
end

fun handle_files_click(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    mods: Mods,
    x: int,
    y: int
): Tabs = let
    val top_y = tree_top_y_of(s)
    val need_sb = tree_overflows(s, s.last_h)
    val on_sb = need_sb andalso ige(y, top_y) andalso ige(x, isub(s.sidew, UI_SCROLLBAR_HIT_WIDTH))
in
    (* The header (its buttons: explorer_header_down) leaves the selected row alone. *)
    if ilt(y, top_y) then (
        s.editor_focused := Off;
        down_select_nothing(s);
        ts
    ) else if on_sb then (
        s.editor_focused := Off;
        begin_tree_scroll_drag(s, y, s.last_h);
        ts
    ) else
        handle_tree_click(pf | s, ts, mods, x, y)
end

fun handle_down_sidebar_click(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    ts: Tabs,
    hit: DownHit
): Tabs =
    case+ hit.zone of
    | DownSidebar() => (
            case+ s.side of
            | SideNone() => ts
            | SideFiles() => (
                    if is_btn(hit.button, BtnLeft) then
                        handle_files_click(pf | s, ts, hit.mods, hit.x, hit.y)
                    else
                        ts
                )
            | SideSearch() => (
                    if is_btn(hit.button, BtnLeft) then
                        handle_search_click(pf | s, ts, hit.x, hit.y)
                    else
                        ts
                )
        )
    | DownMenu() => ts
    | DownResize() => ts
    | DownTopbar() => ts
    | DownEditor() => ts

fun open_tree_context(s: &App_record >> _, f: !Font, r: !Rend, hit: DownHit): void =
    if not(is_side_files(s.side)) then
        ()
    else let
        val row = tree_source_at_y(s, hit.y)
        val valid_row = ige(row, 0) andalso ilt(row, s.tn)
        val mv = (
            if valid_row then
                MenuVarTreeItem
            else
                MenuVarTreeEmpty
        ): MenuVariant
        val () = font_set_px(f, s.fontpx)
        val mw = imin(imax(40, isub(s.last_w, 8)), menu_var_measure_width(f, r, mv))
        val () = s.menuw := mw
        var mx = hit.x
        var my = hit.y
        val () = menu_clamp_root(mv, mx, my, mw, s.last_w, s.last_h)
        val () = s.menux := mx
        val () = s.menuy := my
        val () = s.menu := MenuFileTree
        val () = s.menu_var := mv
        val () = s.menu_sub := SubNone
        val () = s.menu_tree_idx := (if valid_row then row else ~1)
        val () = s.sel := (if valid_row then row else ~1)
    in
        app_fsm_step(s, ActOpenMenu(MenuFileTree))
    end

fun place_context(s: &App_record >> _, hit: DownHit): void = let
    val () = s.menux := hit.x
in
    s.menuy := hit.y
end
