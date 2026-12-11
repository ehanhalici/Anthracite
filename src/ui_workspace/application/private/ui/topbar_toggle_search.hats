fun topbar_toggle_search(pf: !Ingress | s: &App_record >> _): void = let
    val () = s.side := (
        if is_side_search(s.side) then
            SideNone
        else
            SideSearch
    )
    val () = s.qfocus := toggle_of(is_side_search(s.side))
    val () =
        if is_side_search(s.side) then
            s.scope := 0
        else
            ()
    val () =
        if is_side_search(s.side) then
            search_job_begin(pf | s)
        else
            search_job_clear(s)
in
    save_app_session(pf | s)
end

fun handle_topbar_action(pf: !Ingress | s: &App_record >> _, w: int, x: int): void = let
    val bw = s.btnw
    val x1 = topbar_btn_x(0)
    val x2 = topbar_btn_x(1)
    val x3 = topbar_btn_x(2)
    val bx = topbar_mode_btn_x(w, s.modew)
    val () = s.editor_focused := Off
in
    if ige(x, bx) andalso ilt(x, iadd(bx, s.modew)) then
        topbar_toggle_view(pf | s)
    else if ige(x, x1) andalso ilt(x, iadd(x1, bw)) then
        topbar_toggle_files(pf | s)
    else if ige(x, x2) andalso ilt(x, iadd(x2, bw)) then
        topbar_toggle_search(pf | s)
    else if ige(x, x3) andalso ilt(x, iadd(x3, bw)) then
        settings_open_window(s)
    else
        ()
end

fun editor_wiki_focus_act(s: &App_record >> _, cur_len: int, target_act: int): void = let
    val () = s.flash_until_ns := s.now + UI_NAVIGATION_FLASH_NS
    val () = sync_open_dirs_from_tree(s)
    val () = sync_tab_pane(s.tab_pane, cur_len, s.split, s.righti)
    val pane = tab_pane_at(s.tab_pane, target_act)
    val () =
        if ieq(pane, 1) then
            (s.righti := target_act; s.focus := On)
        else
            (s.active := target_act; s.focus := Off)
in
end

fun editor_wiki_focus(pf: !Ingress | s: &App_record >> _, ts: !Tabs, old_len: int): void = let
    val cur_len = tabs_len(ts)
    val target_act =
        if igt(cur_len, old_len) then
            arith_sub(cur_len, 1)
        else
            s.active
    val () = editor_wiki_focus_act(s, cur_len, target_act)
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
        ts
    )
end

(* Reading mode: a plain left press on a link puts the caret where the release opens it from;
   true when the release may open (tabs_link_press). *)
fun reading_link_opens(
    f: !Font,
    r: !Rend,
    mode: ViewMode,
    ts: !Tabs,
    mods: Mods,
    x: int,
    y: int,
    ox: int,
    oy: int,
    half: int,
    idx: int,
    editor: Toggle,
    scratch: &Buf >> _
): bool =
    if is_view_read(mode) andalso is_on(editor) andalso not(mods.shift) then
        tabs_link_press(f, r, ts, idx, x, y, ox, oy, half, font_line_h(f), scratch)
    else
        false

fun editor_click_hit(
    pf: !Ingress | f: !Font,
    r: !Rend,
    s: &App_record >> _,
    ts: Tabs,
    mods: Mods,
    x: int,
    y: int,
    ox: int,
    oy: int,
    half: int,
    idx2: int,
    editor: Toggle
): Tabs = let
    val keep = mods.shift
    val is_alt = mods.alt
    val () = font_set_px(f, s.doc_fontpx)
    val doc_lh = font_line_h(f)
    val ts4 = click_go(
        f,
        r,
        ts,
        idx2,
        x,
        y,
        ox,
        oy,
        half,
        doc_lh,
        s.scratch,
        toggle_of(keep),
        s.hitk,
        s.hiti,
        editor
    )
    val opens =
        reading_link_opens(f, r, s.viewmode, ts4, mods, x, y, ox, oy, half, idx2, editor, s.scratch)
    val () = s.click_link := toggle_of(opens)
    val column = tab_text_column(f, r, ts4, idx2, ox, half)
    val colx_hit = column.x
    val arr_min = gutter_num_end_x(f, r, colx_hit)
    val on_arrow =
        is_on(editor) andalso ige(x, arr_min) andalso ilt(x, colx_hit) andalso ige(s.hiti, 0)
    val on_task =
        is_on(editor)
            andalso is_kind(s.hitk, KTask)
            andalso ige(x, colx_hit)
            andalso ilt(x, iadd(colx_hit, 36))
            andalso ige(s.hiti, 0)
    val ts4_a = toggle_go(ts4, idx2, s.hiti, is_alt, toggle_of(on_arrow))
    val ts4_b = toggle_task_go(pf | ts4_a, idx2, s.hiti, toggle_of(on_task))
in
    ts4_b
end

(* A wiki click: in a new tab when the click held ctrl, else in place. *)
fun app_wiki_go(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: int,
    new_tab: Toggle,
    target_act: &int >> _
): Tabs =
    case+ new_tab of
    | On() => app_embedded_navigation(pf | ts, idx, s.vault, s.cache, target_act, s.closed)
    | Off() => app_embedded_nav_in_place(pf | s, ts, idx, target_act)

fun assign_new_tab_pane(
    s: &App_record >> _,
    origin_pane: int,
    old_len: int,
    cur_len: int,
    target_act: int
): void =
    if igt(cur_len, old_len) andalso ige(target_act, old_len) then
        tab_pane_put(s.tab_pane, target_act, origin_pane)
    else
        ()

(* After a click in the editor: an image delete and a clear the menu asked for. *)
fun editor_post_click(
    s: &App_record >> _,
    ts4: Tabs,
    idx: int,
    imgdel: Toggle,
    clear: Toggle
): Tabs = let
    val ts6 = del_go(ts4, idx, s.hiti, imgdel)
in
    clear_go(ts6, idx, clear)
end

fun is_zone_editor(z: DownZone): bool =
    case+ z of
    | DownEditor() => true
    | DownMenu() => false
    | DownResize() => false
    | DownTopbar() => false
    | DownSidebar() => false

fun is_zone_topbar(z: DownZone): bool =
    case+ z of
    | DownTopbar() => true
    | DownMenu() => false
    | DownResize() => false
    | DownSidebar() => false
    | DownEditor() => false

fun begin_embedded_selection(
    s: &App_record >> _,
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    index: int,
    hit: DownHit,
    ox: int,
    oy: int,
    width: int
): void = let
    val rel_y = isub(hit.y, isub(oy, s.tb_h))
    val selected = tabs_embed_select(
        f,
        r,
        tabs,
        index,
        hit.x,
        rel_y,
        ox,
        width,
        font_line_h(f),
        s.vault,
        s.cache,
        s.scratch,
        Off
    )
in
    ()
end

fun reset_click_track(s: &App_record >> _): void = let
    val () = s.last_click_ns := 0L
    val () = s.last_click_pos := ~1
in
end

fun record_single_click(
    s: &App_record >> _,
    idx: int,
    x: int,
    y: int,
    pos: int,
    now: lint
): void = let
    val () = s.last_click_ns := now
    val () = s.last_click_x := x
    val () = s.last_click_y := y
    val () = s.last_click_pos := pos
    val () = s.last_click_tab := idx
in
end

fun select_double_click_word(s: &App_record >> _, ts: Tabs, idx: int, cur_pos: int): Tabs = let
    val target_pos =
        if ige(s.last_click_pos, 0) then
            s.last_click_pos
        else
            cur_pos
    val ts1 = tabs_select_word_at(ts, idx, target_pos)
    val ts2 = (
        if ieq(tabs_caret(ts1, idx), tabs_anchor(ts1, idx)) then
            tabs_select_word_at(ts1, idx, cur_pos)
        else
            ts1
    ): Tabs
    val () = reset_click_track(s)
    val () = s.drag := DragNone
    val () = s.downx := ~1
    val () = s.downy := ~1
in
    ts2
end

(* A plain left click in the editor: a second one close in time and place selects the word. *)
fun apply_editor_double_click(s: &App_record >> _, ts: Tabs, idx: int, x: int, y: int): Tabs = let
    val now = s.now
    val cur_pos = tabs_caret(ts, idx)
    val is_dbl =
        ieq(idx, s.last_click_tab)
            andalso click_is_double(
                s.last_click_ns,
                now,
                s.last_click_x,
                s.last_click_y,
                x,
                y,
                s.run.double_click_ms,
                CLICK_TOL_PX
            )
in
    if is_dbl then
        select_double_click_word(s, ts, idx, cur_pos)
    else (
        record_single_click(s, idx, x, y, cur_pos, now);
        ts
    )
end

fun handle_editor_normal_click(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    ts: Tabs,
    hit: DownHit,
    idx: int,
    ox: int,
    oy: int,
    half: int,
    imgdel: Toggle,
    clear: Toggle,
    editor: Toggle
): Tabs = let
    val () =
        if is_on(editor) then (
            s.drag := DragEditor;
            s.downx := hit.x;
            s.downy := hit.y
        ) else
            ()
    val keep = hit.mods.shift
    val idx2 = pane_of(s.focus, s.active, s.righti)
    val ts4 = editor_click_hit(pf | f, r, s, ts, hit.mods, hit.x, hit.y, ox, oy, half, idx2, editor)
    val () =
        if is_on(editor) then
            begin_embedded_selection(s, f, r, ts4, idx2, hit, ox, oy, half)
        else
            ()
    val res = editor_post_click(s, ts4, idx, imgdel, clear)
in
    if is_off(editor) orelse keep then
        (reset_click_track(s); res)
    else
        apply_editor_double_click(s, res, idx2, hit.x, hit.y)
end

fun begin_editor_body_click(
    s: &App_record >> _,
    ts: !Tabs,
    idx2: int,
    pane: int,
    doc_oy: int,
    doc_lh: PxSumNat,
    hit_y: int,
    is_ctrl: bool
): void = let
    val raw_hit = tabs_point_was_raw(ts, idx2, hit_y, doc_oy, doc_lh, s.viewmode)
    val was_raw = is_on(s.editor_focused) andalso ieq(pane, s.cursor_pane) andalso raw_hit
    val () = s.click_was_raw := toggle_of(was_raw)
    val () = s.click_ctrl := toggle_of(is_ctrl)
    val () = s.editor_focused := On
    val () = s.cursor_pane := pane
in
    tabs_sync_cursor_focus(ts, true, idx2)
end

fun handle_editor_body_click(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    ts: Tabs,
    hit: DownHit,
    idx: int,
    ox: int,
    half: int,
    pane: int,
    is_left: Toggle,
    is_pan: Toggle,
    imgdel: Toggle,
    clear: Toggle
): Tabs = let
    val () = font_set_px(f, s.doc_fontpx)
    val doc_lh = font_line_h(f)
    val doc_oy = pane_content_top_y(
        f,
        r,
        ts,
        pane_of(s.focus, s.active, s.righti),
        ox,
        half,
        doc_top_y_of(s),
        doc_lh
    )
    val () = s.doc_top_y := doc_oy
    val sb_hit =
        is_on(is_left)
            andalso ige(hit.y, doc_oy)
            andalso ige(hit.x, isub(iadd(ox, half), UI_SCROLLBAR_HIT_WIDTH))
            andalso igt(doc_pane_total_h(s, pane), s.doc_vh)
    val idx2 = pane_of(s.focus, s.active, s.righti)
in
    if is_on(is_left) andalso ilt(hit.y, doc_oy) then
        (s.editor_focused := Off; ts)
    else if is_on(is_pan) then
        (begin_editor_pan_tabs(s, ts, pane, hit.y); ts)
    else if sb_hit then
        begin_doc_scroll_drag_tabs(s, ts, pane, hit.y, s.last_h)
    else let
        val () =
            if is_on(is_left) then
                begin_editor_body_click(s, ts, idx2, pane, doc_oy, doc_lh, hit.y, hit.mods.ctrl)
            else
                ()
    in
        handle_editor_normal_click(
            pf | s,
            f,
            r,
            ts,
            hit,
            idx,
            ox,
            doc_oy,
            half,
            imgdel,
            clear,
            is_left
        )
    end
end

fun handle_editor_click(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    ts: Tabs,
    w: int,
    hit: DownHit,
    idx: int,
    imgdel: Toggle,
    clear: Toggle
): Tabs = let
    val zone_ed = is_zone_editor(hit.zone)
    val is_left = zone_ed andalso is_btn(hit.button, BtnLeft)
    val is_pan =
        zone_ed andalso (is_btn(hit.button, BtnMiddle) orelse (is_left andalso hit.mods.alt))
    val pw0 = isub(w, hit.sidew)
    val half = if is_on(s.split) then idiv(pw0, 2) else pw0
    val foc =
        (is_left orelse is_pan) andalso is_on(s.split) andalso ige(hit.x, iadd(hit.sidew, half))
    val () =
        if is_left orelse is_pan then
            (s.focus := toggle_of(foc); s.qfocus := Off)
        else
            ()
    val ox =
        if is_on(s.focus) then
            iadd(hit.sidew, half)
        else
            hit.sidew
    val pane = if is_on(s.focus) then 1 else 0
    val pw =
        if is_on(s.split) andalso is_on(s.focus) then
            isub(pw0, half)
        else
            half
in
    if is_left andalso ilt(hit.y, doc_top_y_of(s)) then
        handle_pane_header_click(pf | f, r, s, ts, pane, hit.x, ox, pw)
    else
        handle_editor_body_click(
            pf | s,
            f,
            r,
            ts,
            hit,
            idx,
            ox,
            pw,
            pane,
            toggle_of(is_left),
            toggle_of(is_pan),
            imgdel,
            clear
        )
end

fun down_pick_tab(pf: !Ingress | s: &App_record >> _, x: int, ti: int, pane: int): void = let
    val () = s.drag := DragNone
    val () = s.dragi := ti
    val () = s.downx := x
    val () = s.downy := s.downy
    val () = s.editor_focused := Off
    val () = s.cursor_pane := pane
    val () =
        if ieq(pane, 1) then
            (s.righti := ti; s.focus := On)
        else
            (s.active := ti; s.focus := Off)
in
    save_app_session(pf | s)
end

fun handle_down_tab_bar_selection{n:nat}(
    pf: !Ingress | s: &App_record >> _,
    ts: !TabList(n),
    f: !Font,
    r: !Rend,
    hit: DownHit,
    tab_x0: int,
    bx: int,
    w: PxPos,
    ti: &int >> _,
    close: &bool >> _
): void = let
    val onbar = is_zone_topbar(hit.zone)
    val mid = pane_mid(side_open_w(s), w)
    val pane = strip_pane_at(s, mid, hit.x)
    val filter = (if is_on(s.split) then pane else ~1)
    val ntabs = tabs_len(ts)
    (* the arrows of a strip that overflows were taken by the press (press_strip_arrows) *)
    val () =
        if onbar andalso ige(hit.x, tab_x0) andalso ilt(hit.x, bx) then let
            val @(st, _) = pane_strip(s, w, mid, pane, ntabs)
            val run = tab_strip_run(st, (strip_memo(s, pane)).scroll)
        in
            tab_hit_run(ts, run, hit.x, filter, s.tab_pane, ti, close)
        end else
            ()
    val on_tab = onbar andalso ige(ti, 0) andalso ilt(ti, ntabs)
    (* Orta tuş sekmeyi kapatma düğmesine basılmış gibi kapatır. *)
    val () =
        if on_tab andalso is_btn(hit.button, BtnMiddle) then
            close := true
        else
            ()
    val pick = on_tab andalso not(close)
in
    if pick then
        down_pick_tab(pf | s, hit.x, ti, pane)
    else
        ()
end

fun text_item_hit(s: &App_record, hit: DownHit, which: TextItem): bool =
    case+ hit.zone of
    | DownMenu() =>
        is_on(hit.inside) andalso is_menu_text(s.menu) andalso ieq(hit.item, text_row(which))
    | DownResize() => false
    | DownTopbar() => false
    | DownSidebar() => false
    | DownEditor() => false

fun image_item_hit(s: &App_record, hit: DownHit, which: ImageItem): bool =
    case+ hit.zone of
    | DownMenu() =>
        is_on(hit.inside) andalso is_menu_image(s.menu) andalso ieq(hit.item, image_row(which))
    | DownResize() => false
    | DownTopbar() => false
    | DownSidebar() => false
    | DownEditor() => false

fun copy_node_span_here{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), ni: int, dst: &Buf >> _): void =
    case+ node_ix(doc_node_count(doc), ni) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} => let
            val st = doc_node_start_at(doc, k)
            val en = doc_node_end_at(doc, k)
            val () = buf_ensure(dst, iadd(isub(en, st), 2))
            val cap = buf_cap(dst)
            val n = doc_slice_buf(doc, st, en, dst, cap)
            val fitted = buf_set_len_checked(dst, if n > 0 then n else 0)
        in
            if fitted then
                ()
            else
                println!("event=copy_node_span status=failed reason=length_outside_capacity")
        end

fun copy_fallback_node_walk{n:nat} .<n>. (
    ts: !TabList(n),
    idx: int,
    ni: int,
    dst: &Buf >> _
): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) =>
        if ieq(idx, 0) then
            copy_node_span_here(doc, ni, dst)
        else
            copy_fallback_node_walk(rest, isub(idx, 1), ni, dst)
