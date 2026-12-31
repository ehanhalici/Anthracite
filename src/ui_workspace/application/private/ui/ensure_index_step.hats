staload "data_font/text/font_text_draw.sats"

fun ensure_index_step(pf: !Ingress | s: &App_record >> _): void = search_job_step(pf | s)

fun draw_tab_drag_buf(f: !Font, r: !Rend, w: PxPos, hx: Px, hy: PxSum, tbuf: !Buf): void =
    ui_draw_chip(
        f,
        r,
        w,
        arith_add(hx, 10),
        max(4, arith_add(hy, 8)),
        24,
        tbuf,
        chip_look_tab_drag()
    )

fun draw_tab_drag_ghost(f: !Font, r: !Rend, s: &App_record, w: PxPos): void =
    if s.dragi >= 0 andalso s.dragi < tabs_len(s.tabs) then let
        var tbuf = buf_make(64)
        val () = tabs_get_title(s.tabs, s.dragi, tbuf)
        val () = draw_tab_drag_buf(f, r, w, s.hoverx, s.hovery, tbuf)
    in
        buf_free(tbuf)
    end else
        ()

fun draw_tab_drag_split_bar(
    f: !Font,
    r: !Rend,
    s: &App_record,
    ox: PxNat,
    pw: Px,
    h: PxPos,
    dp: PaneIx
): void = let
    val half = px_half(pw)
    val mid = arith_add(ox, half)
    val th = s.tb_h
    val on_bar = s.hovery < th
    val y0 = (if on_bar then 2 else th): PxSumNat
    val h0 = (
        if on_bar then
            arith_sub(th, 4)
        else
            arith_sub(h, th)
    ): PxSum
in
    if dp = 0 andalso s.hoverx >= mid then (
        if on_bar then
            ui_draw_border(
                r,
                arith_add(mid, 4),
                y0,
                arith_sub(pw, arith_add(half, 8)),
                h0,
                2,
                col_accent()
            )
        else
            draw_drop_target(f, r, mid, y0, arith_sub(pw, half), h0, "Sag Bolmeye Tasi")
    ) else if dp = 1 andalso s.hoverx < mid then (
        if on_bar then
            ui_draw_border(r, ox, y0, arith_sub(half, 4), h0, 2, col_accent())
        else
            draw_drop_target(f, r, ox, y0, half, h0, "Sol Bolmeye Tasi")
    ) else
        ()
end

fun draw_tab_drag_overlay(
    f: !Font,
    r: !Rend,
    s: &App_record,
    ox: PxNat,
    pw: Px,
    w: PxPos,
    h: PxPos
): void =
    if is_drag_tab(s.drag) then let
        val half = px_half(pw)
        val mid = arith_add(ox, half)
        val th = s.tb_h
        val eh = arith_sub(h, th)
        val dp = tab_pane_at(s.tab_pane, s.dragi)
        val () =
            if not(is_on(s.split)) then (
                if s.hoverx >= mid andalso s.hovery >= th then
                    draw_drop_target(f, r, mid, th, arith_sub(pw, half), eh, "Bolunmus Sayfa Ac")
                else
                    ()
            ) else
                draw_tab_drag_split_bar(f, r, s, ox, pw, h, dp)
    in
        draw_tab_drag_ghost(f, r, s, w)
    end else
        ()

fun draw_panes(pf: !Ingress | f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void =
    case+ a of
    | @APP(s) => let
            val () = layout_fit(s, w)
            val () = window_measured(s, w, h)
            val () = ensure_index_step(pf | s)
            val () = font_set_px(f, s.fontpx)
            val () = ensure_chrome(f, r, s)
            val () =
                if is_side_none(s.side) orelse is_on(s.narrow) then
                    ()
                else let
                    val max_sw = max(UI_SIDEBAR_MIN_WIDTH, arith_sub(w, 260))
                in
                    if s.sidew > max_sw then s.sidew := max_sw else ()
                end
            val sidew = side_open_w(s)
            val ox = sidew
            val pw = max(1, arith_sub(w, sidew))
            val lh = font_line_h(f)
            val half = pane_half(s.split, pw)
            val () = rend_rect(r, 0, 0, w, h, col_bg())
            val () = draw_topbar_chrome(f, r, s, w)
            val page_h = page_height(s, h)
            val () = sheet_settles(s, f, r, w, h)
            val () = draw_editor_panes(f, r, s, ox, half, w, page_h)
            val () = draw_tab_drag_overlay(f, r, s, ox, pw, w, h)
            val () = font_set_px(f, s.fontpx)
            val () =
                if is_on(s.narrow) then
                    draw_narrow_top(f, r, s, w)
                else
                    draw_topbar_mode(f, r, s, w)
        in
            fold@(a)
        end

fun ui_draw_prompt(f: !Font, r: !Rend, a: !App): void =
    case+ a of
    | @APP(s) => let
            val rows = menu_rows_of(s)
            val () = draw_prompt(f, r, s.promptb, s.line_sel, s.prompt, rows)
        in
            fold@(a)
        end

typedef OverlaySnap = @{
    side = Sidebar,
    prompt = PromptKind,
    menu = MenuKind,
    mv = MenuVariant,
    rows = MenuRows,
    sub = SubmenuL1,
    mx = Px,
    my = PxSum,
    mw = PxSumNat,
    sx = Px,
    sy = PxSum,
    sw = PxSumNat,
    modal = AppModal
}

fun draw_overlay_blur(r: !Rend, ov: OverlaySnap, w: PxPos, h: PxPos): void = let
    val menu_open = not(is_menu_none(ov.menu))
    val mh = (
        if menu_open then
            menu_var_height(ov.mv, ov.rows)
        else
            0
    ): natLte(514)
    val sub_open = menu_open andalso not(is_sub_none(ov.sub)) andalso menu_sub_count(ov.sub) > 0
    val sh = (
        if sub_open then
            menu_sub_height(ov.sub, ov.rows)
        else
            0
    ): natLte(514)
    val floating_p = is_prompt_newfile(ov.prompt) orelse is_prompt_newfolder(ov.prompt)
    val modal = not(modal_is_none(ov.modal))
    val active = floating_p orelse mh > 0 orelse modal
    val () = if active then rend_capture(r) else ()
    val () =
        if modal then
            rend_blur_rect(r, 0, 0, w, h, 8)
        else
            ()
    val () =
        if floating_p then let
            val at = prompt_box(ov.rows)
        in
            rend_blur_rect(r, at.x, at.y, at.w, at.h, 6)
        end else
            ()
    val () =
        if mh > 0 then
            rend_blur_rect(r, ov.mx, ov.my, ov.mw, mh, 6)
        else
            ()
in
    if sh > 0 then
        rend_blur_rect(r, ov.sx, ov.sy, ov.sw, sh, 6)
    else
        ()
end

fun app_overlay_state(a: !App): OverlaySnap =
    case+ a of
    | @APP(s) => let
            val mw = if s.menuw > 0 then s.menuw else UI_MENU_WIDTH
            (* a sheet and the settings of a narrow window hide or darken what is behind, with no blur *)
            val menu = (if is_on(s.narrow) then MenuNone else s.menu): MenuKind
            val modal = (
                case+ app_modal(s) of
                | ModalSettings() =>
                    if is_on(s.narrow) then
                        ModalNone()
                    else
                        ModalSettings()
                | ModalMerge() => ModalMerge()
                | ModalVault() => ModalVault()
                | ModalNone() => ModalNone()
            ): AppModal
            val result: OverlaySnap = @{
                side = s.side,
                prompt = s.prompt,
                menu = menu,
                mv = s.menu_var,
                rows = menu_rows_of(s),
                sub = s.menu_sub,
                mx = s.menux,
                my = s.menuy,
                mw = mw,
                sx = s.menu_sub_x,
                sy = s.menu_sub_y,
                sw = s.menu_sub_w,
                modal = modal
            }
        in
            fold@(a);
            result
        end

fun draw_app_hover_overlays(f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void =
    case+ a of
    | @APP(s) => let
            val page_h = page_height(s, h)
            val () = draw_selection_ends(f, r, s, w, page_h)
            val () = draw_file_drag_overlay(f, r, s, w, h)
            val () =
                if is_on(s.narrow) then let
                    val () = draw_narrow_bottom(f, r, s, w, h)
                    val () = draw_name_opened(f, r, s, w)
                in
                    draw_note_cards(f, r, s, w, h)
                end else
                    draw_tab_tooltip(f, r, s, w)
            val () = draw_link_peek_frame(f, r, s, w, h)
            val () = draw_name_tip(f, r, s, w, h)
        in
            fold@(a)
        end

(* One drawing of the frame: its panes, sidebar and overlays. *)
fun draw_pass_body(pf: !Ingress | f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void = let
    val t_panes = performance_mark()
    val () = draw_panes(pf | f, r, a, w, h)
    val () = performance_mark_end(PERF_PHASE_DRAW_PANES, t_panes)
    val ov = app_overlay_state(a)
    val t_side = performance_mark()
    val () =
        if not(is_side_none(ov.side)) then
            draw_side(pf | f, r, a, h)
        else
            ()
    val () = performance_mark_end(PERF_PHASE_DRAW_SIDEBAR, t_side)
    val t_over = performance_mark()
    val () = draw_app_hover_overlays(f, r, a, w, h)
    val () = draw_overlay_blur(r, ov, w, h)
    val () = ui_draw_prompt(f, r, a)
    val () = app_draw_menu(f, r, a, w, h)
    val () = draw_settings_window(f, r, a, w, h)
    val () = draw_vault_select(f, r, a, w, h)
    val () = draw_merge_window(f, r, a, w, h)
    val () = ui_draw_notice(f, r, a, w, h)
in
    performance_mark_end(PERF_PHASE_DRAW_OVERLAYS, t_over)
end

(* The pass's share of the background work, sized from the passes timed so far. *)
fun work_pass_begin(a: !App): WorkQuota =
    case+ a of
    | @APP(s) => let
            val quota = work_rate_quota(s.work_rate)
            val () = cache_work_begin(s.cache, s.now, quota)
        in
            fold@(a);
            quota
        end

(* The pass ran from start to now: what it used of its share teaches the cost of a unit. *)
fun work_pass_end(pf: !Ingress | a: !App, quota: WorkQuota, start: Tick): void =
    case+ a of
    | @APP(s) => let
            val stop = ingress_tick(pf | )
            val left = cache_work_left(s.cache)
            val () = s.work_rate := work_rate_learn(s.work_rate, quota, left, start, stop)
        in
            fold@(a)
        end

(* One drawing of the frame as the cache's work begins: the shell times it to size the next
   pass's background work (the core reads no clock). *)
fun draw_pass(pf: !Ingress | f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void = let
    val start = ingress_tick(pf | )
    val quota = work_pass_begin(a)
    val () = draw_pass_body(pf | f, r, a, w, h)
in
    work_pass_end(pf | a, quota, start)
end

(* What the renderer asked during the pass is answered (render_settle); true when it did ask. *)
fun app_settle(pf: !Ingress | a: !App): bool =
    case+ a of
    | @APP(s) => let
            val asked = render_settle(pf | s.cache)
        in
            fold@(a);
            asked
        end

(* The frame has answers it could not draw with yet: a frame follows at once. *)
fun app_frame_continues(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = cache_work_mark_pending(s.cache)
        in
            fold@(a)
        end

(* The passes a frame may be drawn again in: each answers one step of what the renderer asks
   (a link, whether its file is there, the note, the nested embeds); what is left goes on in
   the next frame. *)
macdef FRAME_SETTLE_PASSES = 16

fun settle_passes{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    f: !Font,
    r: !Rend,
    a: !App,
    w: PxPos,
    h: PxPos
): void =
    if app_settle(pf | a) then (
        if left = 0 then
            app_frame_continues(a)
        else let
            val () = rend_begin(r, w, h)
            val () = draw_pass(pf | f, r, a, w, h)
        in
            settle_passes(pf | left - 1, f, r, a, w, h)
        end
    ) else
        ()

(* The most entries the memo keeps between refreshes: every lookup scans it. *)
macdef ANSWER_MEMO_LIMIT = 512

(* The frame's answers. The files are not asked unless something told that they changed: a
   watcher of the vault (the answers are stale), or of the unsaved copies (watch_poll asked
   those again itself). While a watcher cannot tell of every change, each frame asks, as a
   read at its start would. A memo grown past its limit is refreshed in two frames running:
   the first keeps what was shown since the last refresh, the second what is shown now. A full
   memo (MEMO_MAX entries) made no request this frame: it is reported, as is a full list of embed
   views (VIEWS_MAX), which takes no new view. *)
fun frame_answers(pf: !Ingress | s: &App_record >> _): void = let
    val watched = ingress_watch_complete(s.watch) andalso ingress_watch_complete(s.copies)
    val count = render_memo_count(s.cache)
    val crowded = count > ANSWER_MEMO_LIMIT
    val () =
        if count >= MEMO_MAX then
            println!("event=memo_ask status=rejected reason=memo_limit limit=", MEMO_MAX)
        else
            ()
    val () =
        if render_embed_view_count(s.cache) >= VIEWS_MAX then
            println!("event=embed_view status=rejected reason=view_limit limit=", VIEWS_MAX)
        else
            ()
in
    if s.answers_stale orelse not(watched) orelse crowded then let
        val () =
            if s.answers_stale then
                render_refresh_changed(pf | s.cache)
            else
                render_refresh(pf | s.cache)
    in
        s.answers_stale := crowded
    end else
        ()
end

(* The work of every open document, the ones no pane shows too: an edit reaches those as well. *)
fun tabs_work_publish{n:nat} .<n>. (ts: !TabList(n)): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) => let
            val () = doc_work_publish(doc)
        in
            tabs_work_publish(rest)
        end

fun app_render_reports(a: !App): void =
    case+ a of
    | @APP(s) => let
            val xs = cache_reports_take(s.cache)
            val work = cache_doc_work_take(s.cache)
            val () = tabs_work_publish(s.tabs)
            prval () = fold@(a)
            val () = pending_work_publish(work)
        in
            render_reports_print(xs)
        end

implement app_draw(pf | a, f, r, w, h) = let
    val t_draw = performance_mark()
    val () =
        case+ a of
        | @APP(s) => let
                val () = (s.last_w := w; s.last_h := h)
                (* The frame's time: the flashes expire against it and the panes draw at it. *)
                val () = s.now := ingress_now(pf | )
                val () =
                    if s.flash_until_ns <= 0LL then
                        ()
                    else if s.now >= s.flash_until_ns then
                        s.flash_until_ns := 0LL
                    else
                        ()
                val () =
                    if s.tree_flash_until_ns <= 0LL then
                        ()
                    else if s.now >= s.tree_flash_until_ns then (
                        s.tree_flash_until_ns := 0LL;
                        s.tree_flash_row := ~1
                    ) else
                        ()
                val () = frame_answers(pf | s)
                val () = app_adopt_tabs(pf | s.tabs, s.now)
                val () =
                    if opt_on(s.run, OptAutosaveOn) then
                        app_autosave(
                            pf | s.notice,
                            s.tabs,
                            s.now,
                            autosave_ns(s.run.autosave_s),
                            s.vault
                        )
                    else
                        ()
                val () = app_merge_sync(pf | s)
                val () = session_write_due(pf | s)
            in
                fold@(a)
            end
    val () = draw_pass(pf | f, r, a, w, h)
    val () = settle_passes(pf | FRAME_SETTLE_PASSES, f, r, a, w, h)
    val () = app_render_reports(a)
in
    performance_mark_end(PERF_PHASE_APP_DRAW, t_draw)
end

implement app_textures_gone(a, f) =
    case+ a of
    | @APP(s) => let
            val () = cache_textures_gone(s.cache)
            prval () = fold@(a)
        in
            font_textures_gone(f)
        end

implement app_trace_frames(a) =
    case+ a of
    | @APP(s) => let
            val on = opt_on(s.run, OptTraceFrames)
            prval () = fold@(a)
        in
            on
        end

(* When the next autosave is due, 0 when none is (also with autosave off). *)
fun autosave_next_at(s: &App_record >> _): Deadline =
    if opt_on(s.run, OptAutosaveOn) then
        autosave_deadline(s.tabs, 0LL, autosave_ns(s.run.autosave_s))
    else
        0LL

implement app_work_pending(pf | a) =
    case+ a of
    | @APP(s) => let
            val pending = cache_work_pending(s.cache)
            val searching = is_side_search(s.side) andalso is_search_running(s.search_state)
            val now = ingress_now(pf | )
            val expired: bool =
                if s.flash_until_ns > 0LL then
                    now >= s.flash_until_ns
                else
                    false
            val tree_expired: bool =
                if s.tree_flash_until_ns > 0LL then
                    now >= s.tree_flash_until_ns
                else
                    false
            val tip_due: bool =
                if s.tip_deadline_ns > 0LL then
                    now >= s.tip_deadline_ns
                else
                    false
            val write_at = autosave_next_at(s)
            val write_due: bool = if write_at > 0LL then now >= write_at else false
            val session_due: bool =
                if s.session_due > 0LL then
                    now >= s.session_due
                else
                    false
            val peek_due = link_peek_due(s, now)
        in
            fold@(a);
            pending
                orelse searching
                orelse expired
                orelse tree_expired
                orelse tip_due
                orelse write_due
                orelse session_due
                orelse peek_due
        end

(* The sooner of two waits, ~1 meaning none. *)
fun sooner_wait{x,y:int | x >= ~1; y >= ~1}(x: int(x), y: int(y)): [z:int | z >= ~1] int(z) =
    if x < 0 then
        y
    else if y < 0 then
        x
    else if x < y then
        x
    else
        y

implement app_idle_wait(pf | a) =
    case+ a of
    | @APP(s) => let
            val now = ingress_now(pf | )
            val d1 = search_flash_wait(now, s.flash_until_ns)
            val d2 = search_flash_wait(now, s.tree_flash_until_ns)
            val d3 = search_flash_wait(now, s.tip_deadline_ns)
            val d4 = search_flash_wait(now, autosave_next_at(s))
            val d5 = search_flash_wait(now, link_peek_due_at(s))
            val d6 = search_flash_wait(now, s.session_due)
            val d12 = sooner_wait(d1, d2)
            val d34 = sooner_wait(d3, d4)
            val d56 = sooner_wait(d5, d6)
            val delay = sooner_wait(sooner_wait(d12, d34), d56)
        in
            fold@(a);
            delay
        end

(* The first KWiki/KEmbed node from k whose span holds the caret, or ~1; each
   step visits one of the n nodes. *)
fun find_wiki_run{n,t:nat | n <= DOC_NODE_MAX}{k:nat | k <= n} .<n-k>. (
    doc: !DocOf(n, t),
    n: int(n),
    caret: TabIx,
    k: int(k)
): [r:int | ~1 <= r; r < n] int(r) =
    if k >= n then
        ~1
    else if doc_node_start_at(doc, k) <= caret
        andalso caret < doc_node_end_at(doc, k)
        andalso (is_kind(doc_node_kind_at(doc, k), KWiki)
            orelse is_kind(doc_node_kind_at(doc, k), KEmbed))
    then
        k
    else
        find_wiki_run(doc, n, caret, k + 1)

fun find_wiki{n,t:nat}(doc: !DocOf(n, t), caret: TabIx): NodeRefOf(n) = let
    prval () = doc_bounds(doc)
in
    find_wiki_run(doc, doc_node_count(doc), caret, 0)
end
