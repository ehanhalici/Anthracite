fun selftest_search_lines{n:nat} .<n>. (left: int(n), body: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = buffer_append_string(body, "plain line\n")
    in
        selftest_search_lines(left - 1, body)
    end

fun selftest_search_state(pf: !Ingress | root: string): App_record = let
    var vault = buf_make(0)
    val () = buffer_append_string(vault, root)
    val path = need_path_in(root, "search-jobs.md")
    var body = buf_make(0)
    val () = buffer_append_string(body, "# Group\n- parent\n  Needle here\n\n")
    val () = selftest_search_lines(60, body)
    val () = buffer_append_string(body, "İĞNE Needle end\n")
    val length = buf_len(body)
    var doc: Doc = doc_open()
    val () = doc_insert_buf(doc, body)
    val wrote = ingress_told("selftest", ingress_write_file(pf | buf_cstr(path), body))
    val () = buf_free(body)
    val tabs = TCons(doc, path, buf_make(0), 0LL, TNil())
in
    selftest_app_make(pf | vault, tabs, ViewEdit())
end

fun selftest_search_release(s: App_record): void = let
    val () = literal_pattern_release(s.search_pattern)
    val () = free_input_bufs(s.clip, s.promptb, s.query, s.tree, s.tmeta, s.topen)
    val () = free_search_bufs(s.hits, s.hmeta, s.scratch, s.imgpath)
    val () = free_index_bufs(s.ixf, s.ixp, s.ixq, s.hjump)
    val () = buf_free(s.notice)
    val () = buf_free(s.field.text)
    val () = buf_free(s.sel_unseen)
    val () = buf_free(s.tree_lines)
    val () = buf_free(s.tree_seen)
    val () = buf_free(s.dirs_unseen)
    val () = ingress_watch_close(s.watch)
    val () = ingress_watch_close(s.copies)
    val () = merge_slot_free(s.merge)
    val () = pending_work_publish(link_peek_note_free(s.peek_note))
    val () = pending_work_publish(card_pages_free(s.card_pages))
    val () = buf_free(s.peek_rel)
    val () = buf_free(s.peek_anchor)
    val () = tab_hist_free(s.tab_hists)
    val () = keymap_free(s.keymap)
in
    free_app_state(
        s.vault,
        s.tabs,
        s.cache,
        s.closed,
        s.vpaths,
        s.vnames,
        s.vmeta,
        s.tab_pane,
        s.open_dirs
    )
end

macdef SELFTEST_SEARCH_FRAME_MICROSECONDS = 2000

(* One step per simulated frame: vault searches finish on worker threads, so
   the steps are spaced like frames instead of running back to back. *)
fun selftest_search_drain{n:nat} .<n>. (pf: !Ingress | left: int(n), s: &App_record >> _): bool =
    if left = 0 then
        false
    else if not(is_search_running(s.search_state)) then
        true
    else let
        val () = search_job_step(pf | s)
        val () =
            if is_search_running(s.search_state) then
                ingress_pause(pf | SELFTEST_SEARCH_FRAME_MICROSECONDS)
            else
                ()
    in
        selftest_search_drain(pf | left - 1, s)
    end

fun selftest_search_query(
    pf: !Ingress | s: &App_record >> _,
    scope: SearchScope,
    text: string
): bool = let
    val () = s.qfocus := On
    val () = s.scope := scope
    val () = s.side := SideSearch
    val () = buffer_clear(s.query)
    val () = buffer_append_string(s.query, text)
    val () = search_job_begin(pf | s)
in
    selftest_search_drain(pf | 100, s)
end

fun selftest_search_raw(pf: !Ingress | s: &App_record >> _): bool = let
    val () = performance_enable(1)
    val () = tabs_work_publish(s.tabs)
    val () = performance_reset()
    val finished = selftest_search_query(pf | s, SEARCH_SCOPE_DOCUMENT, "nEeDlE")
    val rows = s.hn
    val generation = s.search_cursor
    val () = search_query_edit(pf | s, EditNone)
    val stable = generation = s.search_cursor andalso rows = s.hn
    val () = tabs_work_publish(s.tabs)
    val raw =
        performance_value(PERF_DOCUMENT_LOADS) = 0ULL
            andalso performance_value(PERF_AST_PARSES) = 0ULL
    val () = performance_enable(0)
in
    finished andalso rows = 3 andalso stable andalso raw
end

(* v as a window coordinate: the first y from y on that equals it (0 when none up to 1000).
   v itself may lie far below the window. *)
fun selftest_px{y:nat | y <= 1000} .<1000-y>. (
    v: intGte(~WINDOW_Y_MAX),
    y: int(y)
): [p:nat | p <= 1000] int(p) =
    if y >= 1000 then
        0
    else if y = v then
        y
    else
        selftest_px(v, arith_add(y, 1))

fun selftest_search_click(pf: !Ingress | s: &App_record >> _, f: !Font, r: !Rend): bool = let
    val () = s.now := ingress_now(pf | )
    val () = rend_begin(r, 800, 600)
    val () = draw_sidebar_search(f, r, s, 280, 600)
    val g = s.search_layout
    val second = arith_add(g.resultsTop, arith_mul(2, g.rowHeight))
    val old = s.tabs
    val () = s.tabs := TNil()
    val clicked = handle_search_click(pf | s, old, 40, selftest_px(arith_add(second, 1), 0))
    val empty = s.tabs
    val () = s.tabs := clicked
    val () = pending_work_publish(tabs_free(empty))
    val line = s.jump_line
    val col = s.jump_col
    val () = draw_editor_panes(f, r, s, 280, 520, 800, 600)
    val jumped =
        case+ s.tabs of
        | TNil() => false
        | TCons(doc, path, title, scroll, rest) => let
                var fst: Nat
                var fen: Nat
                val f_line = doc_get_flash_span(doc, ingress_now(pf | ), fst, fen)
                val caret_line = doc_line_of(doc, doc_caret(doc))
            in
                scroll > 0LL
                    andalso caret_line = line
                    andalso gap_is(doc_caret(doc), doc_line_start(doc, caret_line), col)
                    andalso f_line = line
                    andalso gap_is(fen, fst, 6)
            end
    val timed = search_flash_wait(ingress_now(pf | ), s.flash_until_ns) > 0
in
    jumped andalso line >= 60 andalso timed
end

fun selftest_search_group_click(pf: !Ingress | s: &App_record >> _): bool = let
    val hdr_cnt = (
        case+ search_result_row(s.hmeta, 0) of
        | ~Some_vt(hdr_hit) => hdr_hit.match_length
        | ~None_vt() => ~1
    ): SearchRowAt
    val g = s.search_layout
    val old = s.tabs
    val () = s.tabs := TNil()
    val closed = handle_search_click(pf | s, old, 12, g.resultsTop)
    val empty = s.tabs
    val () = s.tabs := closed
    val () = pending_work_publish(tabs_free(empty))
    val hidden = search_visible_count(s.hmeta, s.ixq)
    val old = s.tabs
    val () = s.tabs := TNil()
    val opened = handle_search_click(pf | s, old, 12, g.resultsTop)
    val empty = s.tabs
    val () = s.tabs := opened
    val () = pending_work_publish(tabs_free(empty))
    val visible = search_visible_count(s.hmeta, s.ixq)
    val old = s.tabs
    val () = s.tabs := TNil()
    val nav = handle_search_click(pf | s, old, 80, g.resultsTop)
    val empty = s.tabs
    val () = s.tabs := nav
    val () = pending_work_publish(tabs_free(empty))
    val nav_ok =
        search_visible_count(s.hmeta, s.ixq) = 3
            andalso s.jump_line = 0
            andalso s.selected_search_row = 0
in
    hdr_cnt = 2 andalso hidden = 1 andalso visible = 3 andalso nav_ok
end

fun selftest_search_expired(pf: !Ingress | state: App_record): @(App_record, bool) = let
    var app = APP(state)
    val () =
        case+ app of
        | @APP(s) => let
                val () = s.search_state := SEARCH_IDLE
                val () = s.flash_until_ns := ingress_now(pf | ) - 1LL
            in
                fold@(app)
            end
    val pending = app_work_pending(pf | app)
    val delay = app_idle_wait(pf | app)
    val+ ~APP(s) = app
in
    (s, pending andalso delay = 0)
end

(* That many rectangles, and as many with round corners. *)
fun selftest_long_frame{n:nat} .<n>. (r: !Rend, left: int(n)): void =
    if left > 0 then let
        val () = rend_rect(r, 0, 0, 1, 1, 0xFFu)
        val () = rend_rrect(r, 0, 0, 8, 8, 2, 0xFFu)
    in
        selftest_long_frame(r, left - 1)
    end else
        ()

fun selftest_search_ui(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    (* a renderer keeps room for the longest frame it had: a longer one than these comes first, so that
       what is still held at the end is what this check left *)
    val () = rend_begin(r, 800, 600)
    val () = selftest_long_frame(r, 2048)
    val () = rend_flush(r)
    val before = mem_live()
    var state: App_record = selftest_search_state(pf | root)
    val raw = selftest_search_raw(pf | state)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    val () = font_set_px(f, 18)
    val () = rend_begin(r, 800, 600)
    val () = draw_sidebar_search(f, r, state, 180, 600)
    val click = selftest_search_click(pf | state, f, r)
    val groups = selftest_search_group_click(pf | state)
    val vault = selftest_search_query(pf | state, SEARCH_SCOPE_VAULT, "iğne")
    val vault_hit = state.hn >= 2
    val cancelled = selftest_search_query(pf | state, SEARCH_SCOPE_DOCUMENT, "absent")
    val empty = state.hn = 0
    val (state, expired) = selftest_search_expired(pf | state)
    val () = font_close(f, r)
    val path = need_path_in(root, "search-jobs.md")
    val removed = ingress_told("selftest", ingress_unlink(pf | buf_cstr(path)))
    val () = buf_free(path)
    val () = selftest_search_release(state)
    val balanced = before = mem_live()
    val ok =
        raw
            andalso native
            andalso click
            andalso groups
            andalso vault
            andalso vault_hit
            andalso cancelled
            andalso empty
            andalso expired
            andalso balanced
            andalso removed
    val () = println!(
        "event=workspace_search raw=",
        raw,
        " click=",
        click,
        " groups=",
        groups,
        " vault=",
        vault,
        " hit=",
        vault_hit,
        " cancelled=",
        cancelled,
        " empty=",
        empty,
        " expired=",
        expired,
        " balanced=",
        balanced
    )
in
    if ok then 1 else 0
end
