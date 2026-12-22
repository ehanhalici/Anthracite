fun topbar_toggle_search(pf: !Ingress | s: &App_record >> _): void = let
    val () =
        if is_side_search(s.side) then let
            val () = s.side := SideNone
            val () = s.qfocus := Off
        in
            search_job_clear(s)
        end else let
            val () = s.side := SideSearch
            val () = s.qfocus := On
            val () = s.scope := 0
        in
            search_job_begin(pf | s)
        end
in
    save_app_session(pf | s)
end

fun handle_topbar_action(pf: !Ingress | s: &App_record >> _, w: PxPos, x: int): void = let
    val bw = s.btnw
    val x1 = topbar_btn_x(0)
    val x2 = topbar_btn_x(1)
    val x3 = topbar_btn_x(2)
    val bx = topbar_mode_btn_x(w, s.modew)
    val () = s.editor_focused := Off
in
    if ige(x, bx) andalso ilt(x, arith_add(bx, s.modew)) then
        topbar_toggle_view(pf | s)
    else if ige(x, x1) andalso ilt(x, arith_add(x1, bw)) then
        topbar_toggle_files(pf | s)
    else if ige(x, x2) andalso ilt(x, arith_add(x2, bw)) then
        topbar_toggle_search(pf | s)
    else if ige(x, x3) andalso ilt(x, arith_add(x3, bw)) then
        settings_open_window(s)
    else
        ()
end

fun editor_wiki_focus_act(s: &App_record >> _, cur_len: int, target_act: int): void = let
    val () = s.flash_until_ns := s.now + UI_NAVIGATION_FLASH_NS
    val () = sync_open_dirs_from_tree(s)
    val () = sync_tab_pane(s.tab_pane, cur_len)
    val pane = tab_pane_at(s.tab_pane, target_act)
    val () =
        if ieq(pane, 1) then
            (s.righti := target_act; s.focus := On)
        else
            (s.active := target_act; s.focus := Off)
in
end

fun point_is_task(on: PointOn): bool =
    case+ on.what of
    | PointTask() => true
    | PointNothing() => false
    | PointLink() => false
    | PointEmbed() => false
    | PointImage() => false

fun point_is_embed(on: PointOn): bool =
    case+ on.what of
    | PointEmbed() => true
    | PointNothing() => false
    | PointLink() => false
    | PointImage() => false
    | PointTask() => false

(* Whether the release of a press opens what the press was on. In a line shown as source (raw) a
   link takes the caret instead. An image opens the link it stands in, if any. In reading mode a
   press with shift selects. *)
fun press_opens(mode: ViewMode, mods: Mods, raw: bool, on: PointOn): bool =
    if is_view_read(mode) andalso mods.shift then
        false
    else
        case+ on.what of
        | PointNothing() => false
        | PointTask() => false
        | PointEmbed() => true
        | PointLink() => not(raw)
        | PointImage() => true

fun editor_click_hit(
    pf: !Ingress | f: !Font,
    r: !Rend,
    s: &App_record >> _,
    ts: Tabs,
    mods: Mods,
    x: int,
    y: int,
    ox: PxSumNat,
    oy: WindowY,
    half: Px,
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
        s.hiti,
        editor
    )
    val column = tab_text_column(f, r, ts4, idx2, ox, half)
    val colx_hit = column.x
    val arr_min = gutter_num_end_x(f, r, colx_hit)
    val on_arrow =
        is_on(editor) andalso ige(x, arr_min) andalso ilt(x, colx_hit) andalso ige(s.hiti, 0)
    val on_task = is_on(editor) andalso point_is_task(s.press_on)
    val depth = (if is_alt then ToggleDeep() else ToggleShallow()): ToggleDepth
    val ts4_a = toggle_go(ts4, idx2, s.hiti, depth, toggle_of(on_arrow))
    val ts4_b = toggle_task_go(pf | ts4_a, idx2, s.press_on.node, toggle_of(on_task))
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

(* A stored pixel size as the natural number it is: (clamp: a height below 0 or past PX_MAX, 2^24
   pixels, is no height the window has; the plain value passes unchanged inside). *)
fun px_nat_of_any(v: int): PxNat = let
    val wide = llint_of_any_int(v)
in
    if wide < 0LL then
        0
    else if wide > 16777216LL then
        PX_MAX_VALUE
    else
        int_of_llint(wide)
end

fun begin_embedded_selection(
    s: &App_record >> _,
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    index: int,
    hit: DownHit,
    ox: PxSumNat,
    oy: WindowY,
    width: Px
): void = let
    val rel_y = arith_sub(hit.y, arith_sub(oy, px_nat_of_any(s.tb_h)))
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
    val () = s.last_click_ns := 0LL
    val () = s.last_click_pos := ~1
in
end

fun record_single_click(
    s: &App_record >> _,
    idx: int,
    x: DragPos,
    y: DragPos,
    pos: int,
    now: Instant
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
    val ts1 = tabs_select_word_at(ts, tab_ix(idx), tab_ix(target_pos))
    val ts2 = (
        if ieq(tabs_caret(ts1, tab_ix(idx)), tabs_anchor(ts1, tab_ix(idx))) then
            tabs_select_word_at(ts1, tab_ix(idx), tab_ix(cur_pos))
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
fun apply_editor_double_click(
    s: &App_record >> _,
    ts: Tabs,
    idx: int,
    x: DragPos,
    y: DragPos
): Tabs = let
    val now = s.now
    val cur_pos = tabs_caret(ts, tab_ix(idx))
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
    ox: PxSumNat,
    oy: WindowY,
    half: Px,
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
        if is_on(editor) andalso point_is_embed(s.press_on) then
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
    doc_oy: WindowY,
    doc_lh: PxSumNat,
    hit: DownHit
): void = let
    val raw_hit = tabs_point_was_raw(ts, idx2, hit.y, doc_oy, doc_lh, s.viewmode)
    val was_raw = is_on(s.editor_focused) andalso ieq(pane, s.cursor_pane) andalso raw_hit
    val () = s.click_opens := toggle_of(press_opens(s.viewmode, hit.mods, was_raw, s.press_on))
    val () = s.click_ctrl := toggle_of(hit.mods.ctrl)
    val () = s.editor_focused := On
    val () = s.cursor_pane := pane
in
    tabs_sync_cursor_focus(ts, true, tab_ix(idx2))
end

(* A left press (it opens, ticks or selects) or a right one (the menu) on the page itself. *)
fun press_asks_point(hit: DownHit, doc_oy: WindowY): bool =
    is_zone_editor(hit.zone)
        andalso ige(hit.y, doc_oy)
        andalso (is_btn(hit.button, BtnLeft) orelse is_btn(hit.button, BtnRight))

fun handle_editor_body_click(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    ts: Tabs,
    hit: DownHit,
    idx: int,
    ox: PxSumNat,
    half: Px,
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
            andalso ige(hit.x, arith_sub(arith_add(ox, half), UI_SCROLLBAR_HIT_WIDTH))
            andalso doc_pane_total_h(s, pane) > llint_of_any_int(s.doc_vh)
    val idx2 = pane_of(s.focus, s.active, s.righti)
in
    if is_on(is_left) andalso ilt(hit.y, doc_oy) then
        (s.editor_focused := Off; ts)
    else if is_on(is_pan) then
        (begin_editor_pan_tabs(s, ts, pane, hit.y); ts)
    else if sb_hit then
        begin_doc_scroll_drag_tabs(s, ts, pane, hit.y, s.last_h)
    else let
        (* asked before the press moves anything: the page is as it is drawn *)
        val () = s.press_on := (
            if press_asks_point(hit, doc_oy) then
                tabs_point_on(
                    f,
                    r,
                    ts,
                    idx2,
                    hit.x,
                    hit.y,
                    ox,
                    doc_oy,
                    half,
                    doc_lh,
                    s.viewmode,
                    s.vault,
                    s.cache,
                    s.scratch
                )
            else
                point_on_none()
        )
        val () =
            if is_on(is_left) then
                begin_editor_body_click(s, ts, idx2, pane, doc_oy, doc_lh, hit)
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
    w: PxPos,
    hit: DownHit,
    idx: int,
    imgdel: Toggle,
    clear: Toggle
): Tabs = let
    val zone_ed = is_zone_editor(hit.zone)
    val is_left = zone_ed andalso is_btn(hit.button, BtnLeft)
    val is_pan =
        zone_ed andalso (is_btn(hit.button, BtnMiddle) orelse (is_left andalso hit.mods.alt))
    val sidew = hit.sidew
    val pw0 = arith_sub(w, sidew)
    val half = pane_half(s.split, pw0)
    val foc =
        (is_left orelse is_pan) andalso is_on(s.split) andalso ige(hit.x, arith_add(sidew, half))
    val () =
        if is_left orelse is_pan then
            (s.focus := toggle_of(foc); s.qfocus := Off)
        else
            ()
    val ox = (
        if is_on(s.focus) then
            arith_add(sidew, half)
        else
            sidew
    ): PxSumNat
    val pane = if is_on(s.focus) then 1 else 0
    val pw = (
        if is_on(s.split) andalso is_on(s.focus) then
            arith_sub(pw0, half)
        else
            half
    ): Px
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

fun down_pick_tab(pf: !Ingress | s: &App_record >> _, x: Px, ti: int, pane: int): void = let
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
    hit: DownHit,
    tab_x0: int,
    bx: int,
    w: PxPos,
    ti: &intGte(~1) >> _,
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

fun copy_node_span_here{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), ni: int, dst: &Buf >> _): void =
    case+ node_ix(doc_node_count(doc), ni) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} => let
            val st = doc_node_start_at(doc, k)
            val en = doc_node_end_at(doc, k)
            (* the span and its two spare bytes, taken in 64 bits: none is nothing to make room
               for, past SZ_MAX bytes buf_ensure ends the process for SZ_MAX + 1 as for the sum *)
            val need = llint_of_int(en) - llint_of_int(st) + 2LL
            val () =
                if need <= 0LL then
                    ()
                else if need <= 1073741824LL then
                    buf_ensure(dst, int_of_llint(need))
                else
                    buf_ensure(dst, SZ_MAX_VALUE + 1)
            val cap = buf_cap(dst)
            val n = doc_slice_buf(doc, st, en, dst, cap)
        in
            buf_extend(dst, n)
        end

fun copy_fallback_node_walk{n,i:nat} .<n>. (
    ts: !TabList(n),
    idx: int(i),
    ni: int,
    dst: &Buf >> _
): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) =>
        if idx = 0 then
            copy_node_span_here(doc, ni, dst)
        else
            copy_fallback_node_walk(rest, arith_sub(idx, 1), ni, dst)
