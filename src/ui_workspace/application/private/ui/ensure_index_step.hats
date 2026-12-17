staload "data_font/text/font_text_draw.sats"

fun ensure_index_step(pf: !Ingress | s: &App_record >> _): void = search_job_step(pf | s)

fun draw_tab_drag_buf(f: !Font, r: !Rend, w: PxPos, hx: Px, hy: PxSum, tbuf: !Buf): void = let
    val n = buf_len(tbuf)
    val tw = (
        if igt(n, 0) then
            font_width_buf(f, r, tbuf, n)
        else
            40
    ): PxNat
    val gw = min(UI_TAB_FIXED_WIDTH, max(64, arith_add(tw, 20)))
    val gx = max(4, min(arith_sub(w, arith_add(gw, 4)), arith_add(hx, 10)))
    val gy = max(4, arith_add(hy, 8))
    val () = ui_draw_shadow(r, gx, gy, gw, 24, 4)
    val () = rend_rect(r, gx, gy, gw, 24, col_menu())
    val () = ui_draw_border(r, gx, gy, gw, 24, 1, col_accent())
in
    if igt(n, 0) then
        (* why: the drawn width is not needed after painting *)
        seen_int(font_draw_buf(f, r, arith_add(gx, 8), arith_add(gy, 3), tbuf, n, col_heading()))
    else
        ()
end

fun draw_tab_drag_ghost(f: !Font, r: !Rend, s: &App_record, w: PxPos): void =
    if ige(s.dragi, 0) andalso ilt(s.dragi, tabs_len(s.tabs)) then let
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
    dp: int
): void = let
    val half = px_half(pw)
    val mid = arith_add(ox, half)
    val th = s.tb_h
    val on_bar = ilt(s.hovery, th)
    val y0 = (if on_bar then 2 else th): PxSumNat
    val h0 = (
        if on_bar then
            arith_sub(th, 4)
        else
            arith_sub(h, th)
    ): PxSum
in
    if ieq(dp, 0) andalso ige(s.hoverx, mid) then (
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
    ) else if ieq(dp, 1) andalso ilt(s.hoverx, mid) then (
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
                if ige(s.hoverx, mid) andalso ige(s.hovery, th) then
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
            val () = ensure_index_step(pf | s)
            val () = font_set_px(f, s.fontpx)
            val () = ensure_chrome(f, r, s)
            val () =
                if is_side_none(s.side) then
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
            val () = draw_editor_panes(f, r, s, ox, half, w, h)
            val () = draw_tab_drag_overlay(f, r, s, ox, pw, w, h)
            val () = draw_topbar_mode(f, r, s, w)
        in
            fold@(a)
        end

fun ui_draw_prompt(f: !Font, r: !Rend, a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = draw_prompt(f, r, s.promptb, s.line_sel, s.prompt)
        in
            fold@(a)
        end

typedef OverlaySnap = @{
    side = Sidebar,
    prompt = PromptKind,
    menu = MenuKind,
    mv = MenuVariant,
    sub = SubmenuL1,
    mx = int,
    my = int,
    mw = int,
    sx = int,
    sy = int,
    sw = int,
    modal = AppModal
}

fun draw_overlay_blur(r: !Rend, ov: OverlaySnap, w: PxPos, h: PxPos): void = let
    val menu_open = not(is_menu_none(ov.menu))
    val mh = if menu_open then menu_var_height(ov.mv) else 0
    val sub_open = menu_open andalso not(is_sub_none(ov.sub)) andalso igt(menu_sub_count(ov.sub), 0)
    val sh = if sub_open then menu_sub_height(ov.sub) else 0
    val floating_p = is_prompt_newfile(ov.prompt) orelse is_prompt_newfolder(ov.prompt)
    val modal = not(modal_is_none(ov.modal))
    val active = floating_p orelse igt(mh, 0) orelse modal
    val () = if active then rend_capture(r) else ()
    val () =
        if modal then
            rend_blur_rect(r, 0, 0, w, h, 8)
        else
            ()
    val () =
        if floating_p then
            rend_blur_rect(r, 12, 68, 256, 56, 6)
        else
            ()
    val () =
        if igt(mh, 0) then
            rend_blur_rect(r, ov.mx, ov.my, ov.mw, mh, 6)
        else
            ()
in
    if igt(sh, 0) then
        rend_blur_rect(r, ov.sx, ov.sy, ov.sw, sh, 6)
    else
        ()
end

fun app_overlay_state(a: !App): OverlaySnap =
    case+ a of
    | @APP(s) => let
            val mw = if igt(s.menuw, 0) then s.menuw else UI_MENU_WIDTH
            val result: OverlaySnap = @{
                side = s.side,
                prompt = s.prompt,
                menu = s.menu,
                mv = s.menu_var,
                sub = s.menu_sub,
                mx = s.menux,
                my = s.menuy,
                mw = mw,
                sx = s.menu_sub_x,
                sy = s.menu_sub_y,
                sw = s.menu_sub_w,
                modal = app_modal(s)
            }
        in
            fold@(a);
            result
        end

fun draw_app_hover_overlays(f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void =
    case+ a of
    | @APP(s) => let
            val () = draw_file_drag_overlay(f, r, s, w, h)
            val () = draw_tab_tooltip(f, r, s, w)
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
    val () = ui_draw_menu(f, r, a)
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

(* What the frame's draws reported (cache_reports_take), logged in the order they were made with
   the texts the draws logged themselves before. *)
fun render_report_print(x: RenderReport): void =
    case+ x of
    | ~ReportImageNoTexture() => println!("event=image_upload status=failed reason=no_texture")
    | ~ReportImageSizeOver(node, height) => println!(
            "event=",
            "image_size",
            " status=rejected reason=",
            "requested_over_px_max",
            " node=",
            node,
            " height=",
            height
        )
    | ~ReportViewNodeCount() =>
        println!("event=view_geometry status=rejected reason=node_count_changed")
    | ~ReportViewerFailed(path) => let
            val () = log_warn_at(
                "src/ui_workspace/render/ui_render.dats",
                1108,
                "VIEWER",
                "Gorsel yuklenemedi",
                buffer_c_string(path)
            )
        in
            buf_free(path)
        end

fun render_reports_print{n:nat} .<n>. (xs: RenderReportList(n)): void =
    case+ xs of
    | ~ReportsNil() => ()
    | ~ReportsCons(x, rest) => let
            val () = render_report_print(x)
        in
            render_reports_print(rest)
        end

fun app_render_reports(a: !App): void =
    case+ a of
    | @APP(s) => let
            val xs = cache_reports_take(s.cache)
            prval () = fold@(a)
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
                        app_autosave(pf | s.tabs, s.now, autosave_ns(s.run.autosave_s), s.vault)
                    else
                        ()
                val () = app_merge_sync(pf | s)
            in
                fold@(a)
            end
    val () = draw_pass(pf | f, r, a, w, h)
    val () = settle_passes(pf | FRAME_SETTLE_PASSES, f, r, a, w, h)
    val () = app_render_reports(a)
in
    performance_mark_end(PERF_PHASE_APP_DRAW, t_draw)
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
            val searching = is_side_search(s.side) andalso ieq(s.search_state, SEARCH_RUNNING)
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
            val peek_due = link_peek_due(s, now)
        in
            fold@(a);
            pending
                orelse searching
                orelse expired
                orelse tree_expired
                orelse tip_due
                orelse write_due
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
            val delay = sooner_wait(sooner_wait(sooner_wait(d1, d2), sooner_wait(d3, d4)), d5)
        in
            fold@(a);
            delay
        end

(* The first KWiki/KEmbed node from k whose span holds the caret, or ~1; each
   step visits one of the n nodes. *)
fun find_wiki_run{n,t:nat | n <= DOC_NODE_MAX}{k:nat | k <= n} .<n-k>. (
    doc: !DocOf(n, t),
    n: int(n),
    caret: int,
    k: int(k)
): [r:int | ~1 <= r; r < n] int(r) =
    if k >= n then
        ~1
    else if ile(doc_node_start_at(doc, k), caret)
        andalso ilt(caret, doc_node_end_at(doc, k))
        andalso (is_kind(doc_node_kind_at(doc, k), KWiki)
            orelse is_kind(doc_node_kind_at(doc, k), KEmbed))
    then
        k
    else
        find_wiki_run(doc, n, caret, k + 1)

fun find_wiki{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), caret: int, k: int): [r:int | ~1 <= r] int(r) =
    case+ node_ix(doc_node_count(doc), k) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = c} => find_wiki_run(doc, doc_node_count(doc), caret, c)
