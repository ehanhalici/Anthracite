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
    val path = selftest_fixture_path(root, "search-jobs.md")
    var body = buf_make(0)
    val () = buffer_append_string(body, "# Group\n- parent\n  Needle here\n\n")
    val () = selftest_search_lines(60, body)
    val () = buffer_append_string(body, "İĞNE Needle end\n")
    val length = buf_len(body)
    var doc: Doc = doc_open()
    val () = doc_insert_buf(doc, body, length)
    val wrote = ingress_write_file(pf | buf_cstr(path), body, length)
    val () = buf_free(body)
    val tabs = TCons(doc, path, buf_make(0), 0, TNil())
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
in
    app_record_make(
        vault,
        tabs,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        18,
        18,
        ViewEdit(),
        false,
        0,
        0,
        true,
        280,
        0,
        km,
        ClosedNone(),
        ingress_now(pf | )
    )
end

fun selftest_search_release(s: App_record): void = let
    val () = literal_pattern_release(s.search_pattern)
    val () = free_input_bufs(s.clip, s.promptb, s.query, s.tree, s.tmeta, s.topen)
    val () = free_search_bufs(s.hits, s.hmeta, s.scratch, s.imgpath)
    val () = free_index_bufs(s.ixf, s.ixs, s.ixp, s.ixb, s.ixq, s.hjump)
    val () = free_font_bufs(s.fpaths, s.fnames, s.fmeta, s.font_path)
    val () = buf_free(s.notice)
    val () = ingress_watch_close(s.watch)
    val () = ingress_watch_close(s.copies)
    val () = merge_slot_free(s.merge)
    val () = link_peek_note_free(s.peek_note)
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
    else if ine(s.search_state, SEARCH_RUNNING) then
        true
    else let
        val () = search_job_step(pf | s)
        val () =
            if ieq(s.search_state, SEARCH_RUNNING) then
                ingress_pause(pf | SELFTEST_SEARCH_FRAME_MICROSECONDS)
            else
                ()
    in
        selftest_search_drain(pf | left - 1, s)
    end

fun selftest_search_query(pf: !Ingress | s: &App_record >> _, scope: int, text: string): bool = let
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
    val () = performance_reset()
    val finished = selftest_search_query(pf | s, SEARCH_SCOPE_DOCUMENT, "nEeDlE")
    val rows = s.hn
    val generation = s.search_cursor
    val () = search_query_edit(pf | s, EditNone)
    val stable = ieq(generation, s.search_cursor) andalso ieq(rows, s.hn)
    val raw =
        performance_value(PERF_DOCUMENT_LOADS) = 0ULL
            andalso performance_value(PERF_AST_PARSES) = 0ULL
    val () = performance_enable(0)
in
    finished andalso ieq(rows, 3) andalso stable andalso raw
end

fun selftest_search_click(pf: !Ingress | s: &App_record >> _, f: !Font, r: !Rend): bool = let
    val () = s.now := ingress_now(pf | )
    val () = rend_begin(r, 800, 600)
    val () = draw_sidebar_search(f, r, s, 280, 600)
    val g = s.search_layout
    val second = arith_add(g.resultsTop, arith_mul(2, g.rowHeight))
    val old = s.tabs
    val () = s.tabs := TNil()
    val clicked = handle_search_click(pf | s, old, 40, arith_add(second, 1))
    val empty = s.tabs
    val () = s.tabs := clicked
    val () = tabs_free(empty)
    val line = s.jump_line
    val col = s.jump_col
    val () = draw_editor_panes(f, r, s, 280, 520, 800, 600)
    val jumped =
        case+ s.tabs of
        | TNil() => false
        | TCons(doc, path, title, scroll, rest) => let
                var fst: int = 0
                var fen: int = 0
                val f_line = doc_get_flash_span(doc, ingress_now(pf | ), fst, fen)
            in
                igt(scroll, 0)
                    andalso ieq(doc_line_of(doc, doc_caret(doc)), line)
                    andalso ieq(isub(doc_caret(doc), doc_line_start(doc, line)), col)
                    andalso ieq(f_line, line)
                    andalso ieq(isub(fen, fst), 6)
            end
    val timed = search_flash_wait(ingress_now(pf | ), s.flash_until_ns) > 0
in
    jumped andalso ige(line, 60) andalso timed
end

fun selftest_search_group_click(pf: !Ingress | s: &App_record >> _): bool = let
    val hdr_cnt = (
        case+ search_result_row(s.hmeta, 0) of
        | ~Some_vt(hdr_hit) => hdr_hit.match_length
        | ~None_vt() => ~1
    )
    val g = s.search_layout
    val old = s.tabs
    val () = s.tabs := TNil()
    val closed = handle_search_click(pf | s, old, 12, g.resultsTop)
    val empty = s.tabs
    val () = s.tabs := closed
    val () = tabs_free(empty)
    val hidden = search_visible_count(s.hmeta, s.ixq)
    val old = s.tabs
    val () = s.tabs := TNil()
    val opened = handle_search_click(pf | s, old, 12, g.resultsTop)
    val empty = s.tabs
    val () = s.tabs := opened
    val () = tabs_free(empty)
    val visible = search_visible_count(s.hmeta, s.ixq)
    val old = s.tabs
    val () = s.tabs := TNil()
    val nav = handle_search_click(pf | s, old, 80, g.resultsTop)
    val empty = s.tabs
    val () = s.tabs := nav
    val () = tabs_free(empty)
    val nav_ok =
        ieq(search_visible_count(s.hmeta, s.ixq), 3)
            andalso ieq(s.jump_line, 0)
            andalso ieq(s.selected_search_row, 0)
in
    ieq(hdr_cnt, 2) andalso ieq(hidden, 1) andalso ieq(visible, 3) andalso nav_ok
end

fun selftest_search_expired(pf: !Ingress | state: App_record): @(App_record, bool) = let
    var app = APP(state)
    val () =
        case+ app of
        | @APP(s) => let
                val () = s.search_state := SEARCH_IDLE
                val () = s.flash_until_ns := ingress_now(pf | ) - 1L
            in
                fold@(app)
            end
    val pending = app_work_pending(pf | app)
    val delay = app_idle_wait(pf | app)
    val+ ~APP(s) = app
in
    (s, pending andalso ieq(delay, 0))
end

fun selftest_search_ui(pf: !Ingress | r: !Rend, root: string): int = let
    val before = mem_live()
    var state: App_record = selftest_search_state(pf | root)
    val raw = selftest_search_raw(pf | state)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 18)
    val () = rend_begin(r, 800, 600)
    val () = draw_sidebar_search(f, r, state, 180, 600)
    val click = selftest_search_click(pf | state, f, r)
    val groups = selftest_search_group_click(pf | state)
    val vault = selftest_search_query(pf | state, SEARCH_SCOPE_VAULT, "iğne")
    val vault_hit = ige(state.hn, 2)
    val cancelled = selftest_search_query(pf | state, SEARCH_SCOPE_DOCUMENT, "absent")
    val empty = ieq(state.hn, 0)
    val (state, expired) = selftest_search_expired(pf | state)
    val () = font_free(f)
    val path = selftest_fixture_path(root, "search-jobs.md")
    val removed = ingress_unlink(pf | buf_cstr(path))
    val () = buf_free(path)
    val () = selftest_search_release(state)
    val balanced = ieq(before, mem_live())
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
