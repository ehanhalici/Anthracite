fun on_up_drop(pf: !Ingress | s: &App_record >> _, w: PxPos, x: Px, y: Px): void =
    case+ s.drag of
    | DragNone() => ()
    | DragSplit() => save_app_session(pf | s)
    | DragFile() =>
        if s.sel >= 0 then
            on_up_move_file(pf | s, x, y, w)
        else
            ()
    | DragTab() => on_up_drag_tab(pf | s, w, x, y)
    | DragEditor() => on_up_editor(pf | s, x, y)
    | DragDocScroll() => save_app_session(pf | s)
    | DragTreeScroll() => ()
    | DragSearchScroll() => ()
    | DragEditorPan() => save_app_session(pf | s)
    | DragEditorFontSlider() => save_app_session(pf | s)
    | DragDocFontSlider() => save_app_session(pf | s)
    | DragSettingsScroll() => ()

fun on_up_clamp_active(s: &App_record >> _): void = let
    val n = tabs_len(s.tabs)
    val () =
        if s.active >= n then
            (* clamp: closing the last tab leaves no tab to select (n = 0), so the active index stays 0 *)
            s.active := max(0, arith_sub(n, 1))
        else
            ()
    val () = if s.active < 0 then s.active := 0 else ()
in
end

implement app_release(pf | a, b, w) =
    case+ a of
    | @APP(s) => let
            val x = b.x
            val y = b.y
            val () = on_up_drop(pf | s, w, x, y)
            val () = s.drag := DragNone
            val () = s.tree_drag_pending := Off
            val () = s.dragi := ~1
            val () = s.downx := ~1
            val () = s.downy := ~1
            val () = app_fsm_step(s, ActEndSplitDrag())
            val () = on_up_clamp_active(s)
        in
            fold@(a)
        end

(* The rows of a sidebar list or the pixels of the document a wheel notch moves: up (negative) or
   down. *)
typedef WheelStep = [d:int | 0 - OPT_VALUE_MAX <= d; d <= OPT_VALUE_MAX] int(d)

fun scroll_tree(s: &App_record >> _, delta: WheelStep, h: PxSumPos): void =
    tree_scroll_to(s, arith_add(s.treescroll, delta), h)

fun scroll_search(s: &App_record >> _, delta: WheelStep): void = let
    val total = search_visible_count(s.hmeta, s.ixq)
    (* clamp: fewer results than rows fit in the panel have no scroll range *)
    val max_scroll = max(0, arith_sub(total, s.search_layout.rows))
in
    (* clamp: scrolling above the first result stops at 0 *)
    s.hscroll := max(0, min(max_scroll, arith_add(s.hscroll, delta)))
end

fun scroll_document(s: &App_record >> _, delta: WheelStep): void = let
    val idx = pane_of(s.focus, s.active, s.righti)
    val pane =
        if is_on(s.split) andalso is_on(s.focus) then
            1
        else
            0
    val total_h = doc_pane_total_h(s, pane)
    val most = total_h - doc_page(s.doc_vh)
    val lim = (
        if total_h <= 0LL then
            100000LL
        else if most > 0LL then
            most
        else
            (* clamp: a document shorter than the view has no scroll range *)
            0LL
    ): DocY
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ph = s.tabs
    val () = s.tabs := tabs_scroll(ts, idx, delta, lim)
in
    pending_work_publish(tabs_free(ph))
end

fun wheel_editor(pf: !Ingress | s: &App_record >> _, b: Pointer, delta: WheelStep): void = let
    val wcmd = keymap_resolve_wheel(s.keymap, b)
in
    if is_cmd(wcmd, CMD_DOC_FONT_INCREASE) then
        apply_doc_font_delta(pf | s, 2)
    else if is_cmd(wcmd, CMD_DOC_FONT_DECREASE) then
        apply_doc_font_delta(pf | s, ~2)
    else
        scroll_document(s, delta)
end

implement app_wheel(pf | a, b, h) =
    case+ a of
    | @APP(s) => let
            val upward = is_btn(b.btn, BtnWheelUp)
            val in_side = not(is_side_none(s.side)) andalso b.x < s.sidew andalso b.y >= s.tb_h
            val notch = s.run.wheel_rows
            val rows = (if upward then arith_sub(0, notch) else notch): WheelStep
            val step = s.run.wheel_px
            val pixels = (if upward then arith_sub(0, step) else step): WheelStep
            (* The vault picker has no list that scrolls (it shows its first rows and counts the
               rest), so the wheel over it does nothing: not the page or the sidebar behind it. *)
            val () = (
                case+ app_modal(s) of
                | ModalMerge() => merge_scroll_by(
                        s,
                        if upward then
                            ~MERGE_SCROLL_STEP
                        else
                            MERGE_SCROLL_STEP
                    )
                | ModalSettings() => settings_scroll_by(
                        s,
                        if upward then
                            ~SETTINGS_SCROLL_STEP
                        else
                            SETTINGS_SCROLL_STEP
                    )
                | ModalVault() => ()
                | ModalNone() =>
                    if wheel_strip(s, b, if upward then TabStepBack else TabStepForward) then
                        ()
                    else if in_side andalso is_side_search(s.side) then
                        scroll_search(s, rows)
                    else if in_side andalso is_side_files(s.side) then
                        scroll_tree(s, rows, h)
                    else if not(in_side) then
                        wheel_editor(pf | s, b, pixels)
                    else
                        ()
            )
        in
            fold@(a)
        end

(* Compacts b[0, n) in place: j <= i < i + rem <= c keeps the read and the write proven. *)
fun sanitize_plain_paste_in{c,i,j,rem:nat | j <= i; i + rem <= c; i + rem <= SZ_MAX} .<rem>. (
    b: !BufN(c),
    i: int(i),
    j: int(j),
    rem: int(rem)
): [r:nat | r <= j + rem] int(r) =
    if rem = 0 then
        j
    else let
        val c = bufn_get(b, i)
        val keep = c >= 32 orelse c = 9 orelse c = 10
    in
        if keep then let
            val () = bufn_set(b, j, c)
        in
            sanitize_plain_paste_in(b, i + 1, j + 1, rem - 1)
        end else
            sanitize_plain_paste_in(b, i + 1, j, rem - 1)
    end

(* The pasted length is at most the capacity, so the compaction reads and writes are proven. *)
fun sanitize_plain_paste_m{c:nat}(b: !BufN(c)): void = let
    val n = bufn_len(b)
    val r = sanitize_plain_paste_in(b, 0, 0, n)
in
    bufn_set_len(b, r)
end

fun on_sel_paste{c:nat}(pf: !Ingress | s: &App_record >> _, b: !BufN(c)): void = let
    val () =
        if is_on(s.paste_plain) then
            sanitize_plain_paste_m(b)
        else
            ()
    val idx = pane_of(s.focus, s.active, s.righti)
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ph = s.tabs
    val ts2 = tabs_ins_bytes(ts, idx, b)
    val () = app_tabs_sync(pf | ts2, idx)
    val () = s.tabs := ts2
    val () = pending_work_publish(tabs_free(ph))
    val () = s.paste := Off
    val () = s.paste_plain := Off
in
end

(* Another client asks for our selection: the clipboard bytes answer it. *)
fun on_sel_request(pf: !Ingress | a: !App, p: !Plat, req: SelRequest): void =
    case+ a of
    | @APP(s) => let
            val () = ingress_answer_request(pf | p, req, s.clip)
        in
            fold@(a)
        end

(* Whether a line editor takes the keys now; the order of on_key: vault path, prompt, query. *)
(* The clipboard text a line editor asked for (Ctrl+V) goes to the editor that takes the keys
   now; none takes it when the focus has left. Only the search query reacts to a change of its
   text (a search); a prompt reads its text at Enter. *)
fun line_paste_arrived{c:nat}(pf: !Ingress | s: &App_record >> _, b: !BufN(c)): void = let
    val () = s.line_paste := Off
    val prompt = line_prompt_has_keys(s)
    val r = (
        if prompt then
            edit_line_paste(s.promptb, s.line_sel, b)
        else if is_on(s.qfocus) then
            edit_line_paste(s.query, s.line_sel, b)
        else
            EditNone
    ): EditResult
in
    if prompt then
        ()
    else
        search_query_edit(pf | s, r)
end

(* A paste that arrived goes into a line editor when one asked for it, else into the document. *)
fun paste_arrived{c:nat}(pf: !Ingress | s: &App_record >> _, b: !BufN(c)): void =
    if is_on(s.line_paste) then
        line_paste_arrived(pf | s, b)
    else if is_on(s.paste) then
        on_sel_paste(pf | s, b)
    else
        ()

(* The selection we asked for arrived: it is inserted only while a paste waits, into a line
   editor when one asked for it, else into the document. *)
implement app_paste(pf | a, b) =
    case+ a of
    | @APP(s) => let
            (* The merge and settings windows take no paste; the vault window's path field does. *)
            val () = (
                case+ app_modal(s) of
                | ModalMerge() => ()
                | ModalSettings() => ()
                | ModalVault() => paste_arrived(pf | s, b)
                | ModalNone() => paste_arrived(pf | s, b)
            )
            val () = bufn_free(b)
        in
            fold@(a)
        end

(* The text of the note at path into out; nothing when no tab has the path or it is empty. *)
fun note_text_at(ts: !Tabs, path: !Buf, out: &Buf >> Buf): void =
    if buf_len(path) = 0 then
        ()
    else if tabs_copy_doc_text(ts, path, out) = 1 then
        ()
    else
        buffer_clear(out)

(* The edited note's text: the tab that takes the keys, found by its path (empty without one). *)
fun app_note_text(s: &App_record, out: &Buf >> Buf): void = let
    val idx =
        if is_on(s.split) andalso s.cursor_pane = 1 then
            s.righti
        else
            s.active
    var path = buf_make(16)
    val () = tabs_get_path(s.tabs, idx, path)
    val () = note_text_at(s.tabs, path, out)
in
    buf_free(path)
end

implement app_text(a, which, out) =
    case+ a of
    | @APP(s) => let
            val () = buffer_clear(out)
            val () = (
                case+ which of
                | AppTextPrompt() => buffer_append_all(out, s.promptb)
                | AppTextQuery() => buffer_append_all(out, s.query)
                | AppTextClip() => buffer_append_all(out, s.clip)
                | AppTextNote() => app_note_text(s, out)
            )
        in
            fold@(a)
        end

implement app_view(a) =
    case+ a of
    | @APP(s) => let
            val v = @{
                active_tab = s.active,
                tree_selection = s.sel,
                tree_scroll = s.treescroll,
                sidebar_width = side_open_w(s),
                doc_font_px = s.doc_fontpx,
                tree_top = tree_top_y_of(s),
                tree_row_height = tree_row_h(s),
                tab_first = s.strip_l.scroll.first
            }: AppView
            prval () = fold@(a)
        in
            v
        end

fun prepare_chrome(pf: !Ingress | a: !App, f: !Font, r: !Rend): void =
    case+ a of
    | @APP(s) => let
            val () = ensure_chrome(f, r, s)
        in
            fold@(a)
        end

implement app_key(pf | a, f, k, text) = let
    var fx: KeyEffects = key_effects_none()
    val () = on_key(pf | a, fx, f, k, text)
in
    fx
end

(* The up / down move app_key left: on the visual rows of the tab it named, then, when the rows
   did not take it (no text engine, no rows), as the plain command, as the key's dispatch did. *)
fun app_key_vertical(pf: !Ingress | a: !App, f: !Font, r: !Rend, fx: &KeyEffects >> _): void =
    if is_cmd(fx.vertical, CMD_NONE) then
        ()
    else
        case+ a of
        | @APP(s) => let
                val idx = fx.vertical_tab
                val () = font_set_px(f, s.doc_fontpx)
                val ts0 = s.tabs
                val () = s.tabs := TNil()
                val (ts1, remaining) = tabs_visual_vertical(f, r, ts0, idx, fx.vertical, s.scratch)
                val ts2 = apply_key(
                    pf | s.notice,
                    ts1,
                    idx,
                    remaining,
                    s.vault,
                    s.clip,
                    s.scratch,
                    fx,
                    s.paste,
                    s.run
                )
                val ph = s.tabs
                val () = s.tabs := ts2
                val () = pending_work_publish(tabs_free(ph))
            in
                fold@(a)
            end

(* The X selection requests of a key or a press: own CLIPBOARD then PRIMARY, or ask for
   CLIPBOARD. *)
fun app_selection_apply(p: !Plat, own: Toggle, paste: Toggle): void = let
    val () =
        if is_on(own) then (
            plat_own(p, SelClipboard());
            plat_own(p, SelPrimary())
        ) else
            ()
in
    if is_on(paste) then
        plat_paste(p, SelClipboard())
    else
        ()
end

fun app_key_selection(p: !Plat, fx: KeyEffects): void =
    app_selection_apply(p, fx.own_selection, fx.request_paste)

(* The shell's half of a key: what needs the renderer, then what needs the platform. *)
fun app_key_effects_apply(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    effects: KeyEffects
): void = let
    var fx: KeyEffects = effects
    val () = app_key_vertical(pf | a, f, r, fx)
in
    app_key_selection(p, fx)
end

(* A key press that typed nothing reaches the editors with an empty text. *)
fun on_key_alone(pf: !Ingress | a: !App, p: !Plat, f: !Font, r: !Rend, k: KeyPress): void = let
    val none = bufn_make(1)
    val fx = app_key(pf | a, f, k, none)
    val () = bufn_free(none)
    val () = key_press_free(k)
in
    app_key_effects_apply(pf | a, p, f, r, fx)
end

fun on_key_text{n:nat}(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    k: KeyPress,
    text: BufN(n)
): void = let
    val fx = app_key(pf | a, f, k, text)
    val () = bufn_free(text)
    val () = key_press_free(k)
in
    app_key_effects_apply(pf | a, p, f, r, fx)
end

(* The shell's half of a press: app_press, what it left with the renderer, then what that asks
   of the platform. *)
fun on_press(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    b: Pointer,
    w: PxPos,
    h: PxPos
): void = let
    val rest = app_press(pf | a, f, b, w, h)
    val fx = app_press_rest(pf | a, f, r, b, w, h, rest)
    val () =
        if plat_shows_field(p) then
            field_pressed(a, b)
        else
            ()
in
    app_selection_apply(p, fx.own_selection, fx.request_paste)
end

fun on_button(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    press: Press,
    b: Pointer,
    w: PxPos,
    h: PxPos
): void =
    case+ press of
    | Pressed() => on_press(pf | a, p, f, r, b, w, h)
    | Released() => app_release(pf | a, b, w)

(* The shell's half of a motion: app_motion, then what it left with the renderer. *)
fun on_motion(pf: !Ingress | a: !App, f: !Font, r: !Rend, m: Spot, w: PxPos): void = let
    val rest = app_motion(pf | a, m, w)
in
    app_motion_rest(pf | a, f, r, m, w, rest)
end

(* A key (with or without text) or a pressed button: ingress names the event's kind once
   (ingress_event_kind), as the loop's repaint does. *)
fun is_press(ev: !DeliveredEvent): bool = let
    val k = ingress_event_kind(ev)
in
    is_kind_ev(k, KindKey) orelse is_kind_ev(k, KindDown)
end

(* The event's time: what it starts (a flash, a double click) is timed from here. *)
fun app_event_now(pf: !Ingress | a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = s.now := ingress_now(pf | )
        in
            fold@(a)
        end

fun app_answer_renderer(pf: !Ingress | a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = render_answer(pf | s.cache)
        in
            fold@(a)
        end

(* What the keyboard on the screen did to the text it was shown; its Enter is the key. *)
fun on_field_edit(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    edit: FieldEdit,
    text: Buf
): void =
    case+ app_field_edit(pf | a, edit, text) of
    | EditDone() => ()
    | EditIsEnter() => let
            val mods = @{ctrl = false, shift = false, alt = false}: Mods
        in
            on_key_alone(pf | a, p, f, r, KeyPressOf(key_code(KeyReturn()), None_vt(), mods))
        end

fun on_system_news(pf: !Ingress | a: !App, p: !Plat, f: !Font, r: !Rend, news: SystemNews): void =
    case+ news of
    | ~NewsEdit(edit, text) => on_field_edit(pf | a, p, f, r, edit, text)
    | ~NewsNone() => ()
    | NewsRest() => app_system_news(pf | a, news)
    | NewsFront() => app_system_news(pf | a, news)
    | NewsFolder(_) => app_system_news(pf | a, news)

(* An event the preview's box did not take: a press or a key closes the box first, as the
   wheel off its box does. *)
fun app_event_route(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    ev: DeliveredEvent,
    w: PxPos,
    h: PxPos
): void = let
    val () =
        if is_press(ev) then
            app_link_peek_dismiss(a)
        else
            ()
in
    case+ ev of
    | ~EvKey(k) => on_key_alone(pf | a, p, f, r, k)
    | ~EvText(k, text) => on_key_text(pf | a, p, f, r, k, text)
    | ~EvButton(press, b) => on_button(pf | a, p, f, r, press, b, w, h)
    | ~EvMotion(m) => on_motion(pf | a, f, r, m, w)
    | ~EvWheel(b) =>
        if app_link_peek_wheel(a, b) then
            ()
        else
            app_wheel(pf | a, b, h)
    | ~EvSelRequest(req) => on_sel_request(pf | a, p, req)
    | ~EvPaste(b) => app_paste(pf | a, b)
    | ~EvNone() => ()
    | ~EvClose() => ()
    | ~EvExpose() => ()
    | ~EvResize(_, _) =>
        if plat_shows_field(p) then
            field_resized(a)
        else
            ()
    | ~EvSelLost() => ()
    | ~EvSystem(news) => on_system_news(pf | a, p, f, r, news)
    | ~EvSignalExit() => ()
end

implement app_event(pf | a, p, f, r, ev, w, h) = let
    val () = app_event_now(pf | a)
    val () = prepare_chrome(pf | a, f, r)
    (* a key or a click dismisses the notice line (a refused note) before it is handled *)
    val () = if is_press(ev) then app_notice_clear(a) else ()
    (* the preview's box takes a press in it, a drag and a release begun there, Escape and the
       copy of its selection (link_peek_events.hats) *)
    val () = (
        case+ app_link_peek_take(pf | a, f, ev) of
        | PeekPassed() => app_event_route(pf | a, p, f, r, ev, w, h)
        | PeekTaken() => ingress_event_free(ev)
        | PeekCopied() => (ingress_event_free(ev); app_selection_apply(p, On, Off))
    )
in
    (* what the event asked of the renderer (a click on an embed asks for its source) is answered *)
    app_answer_renderer(pf | a)
end

(* The first KImage node from i, or ~1; each step visits one of the n nodes. *)
fun find_img_run{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    doc: !DocOf(n, t),
    n: int(n),
    i: int(i)
): NodeRefOf(n) =
    if i >= n then
        ~1
    else if is_kind(doc_node_kind_at(doc, i), KImage) then
        i
    else
        find_img_run(doc, n, i + 1)

fun find_img{n,t:nat}(doc: !DocOf(n, t)): NodeRefOf(n) = let
    prval () = doc_bounds(doc)
in
    find_img_run(doc, doc_node_count(doc), 0)
end

(* The y and height of node ni, (~1, 0) when there is none. *)
fun node_y_height{n,t:nat}(doc: !DocOf(n, t), ni: NodeRefOf(n)): @(WindowY, WindowH) =
    if ni < 0 then
        @(~1, 0)
    else
        @(docpx_offset(doc_node_top_at(doc, ni), 0LL), docpx_height(doc_node_extent_at(doc, ni)))

fun selftest_write_notes(pf: !Ingress | root: string): natLte(1) = let
    val f1 = need_path_in(root, "a.md")
    val f2 = need_path_in(root, "b.md")
    var body = buf_make(32)
    val () = buffer_append_string(body, "anthracite bir\n")
    val w1 = app_write_text(pf | f1, body)
    val () = buffer_clear(body)
    val () = buffer_append_string(body, "anthracite iki\n")
    val w2 = app_write_text(pf | f2, body)
    val () = buf_free(f1)
    val () = buf_free(f2)
    val () = buf_free(body)
in
    (if w1 = 1 andalso w2 = 1 then 1 else 0)
end

fun selftest_search(pf: !Ingress | d1: !Buf): natLte(1) = let
    var q = buf_make(16)
    val () = buffer_append_string(q, "anthracite")
    val writes_ok = selftest_write_notes(pf | buffer_c_string(d1))
    var hits = buf_make(64)
    var hmeta = buf_make(64)
    var hn: natLte(200) = 0
    val () = app_refresh_search(pf | d1, q, hits, hmeta, hn)
    val search_ok = if hn >= 2 andalso writes_ok = 1 then 1 else 0
    val () = buf_free(q)
    val () = buf_free(hits)
    val () = buf_free(hmeta)
in
    search_ok
end

fun selftest_img_resize(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    var doc: Doc = doc_open()
    val s = "![[anth-t.png|68x90]]\n"
    val () = (
        case+ strlen_of(s) of
        | ~StrlenFits(n) => doc_insert(doc, c_str_ptr(s), n)
        | ~StrlenTooLong() => ()
    )
    var cache: Cache = cache_empty()
    var vault = buf_make(8)
    val () = buffer_append_string(vault, root)
    (* why: the document height is not what the test checks; the image node's height is *)
    val _ = render_prepare(pf | f, doc, cache, r, vault, 18, 720, ViewEdit)
    val () = font_close(f, r)
    val ii = find_img(doc)
    val @(_, ih) = node_y_height(doc, ii)
    val ok = if native andalso ih = 90 then 1 else 0
    val () = pending_work_publish(doc_free(doc))
    val () = buf_free(vault)
    val () = pending_work_publish(cache_free(cache))
in
    ok
end

fun selftest_external_link(): natLte(1) = let
    var doc: Doc = doc_open()
    val s = "Check [MathJax](https://www.mathjax.org/) here\n"
    val () = (
        case+ strlen_of(s) of
        | ~StrlenFits(n) => doc_insert(doc, c_str_ptr(s), n)
        | ~StrlenTooLong() => ()
    )
    val lnk = find_link(doc, 10)
    var url = buf_make(16)
    val () = take_if(doc, lnk, url)
    val ext = is_external_prefix(url)
    val ok = if lnk >= 0 andalso ext then 1 else 0
    val () = buf_free(url)
    val () = pending_work_publish(doc_free(doc))
in
    ok
end

fun selftest_quote_prefix(): natLte(1) = let
    var doc: Doc = doc_open()
    val s = "> [!NOTE] Not\n"
    val () = (
        case+ strlen_of(s) of
        | ~StrlenFits(n) => doc_insert(doc, c_str_ptr(s), n)
        | ~StrlenTooLong() => ()
    )
    val pfx = line_quote_prefix(doc, 0, 13)
    val ok = if pfx = 2 then 1 else 0
    val () = pending_work_publish(doc_free(doc))
in
    ok
end
