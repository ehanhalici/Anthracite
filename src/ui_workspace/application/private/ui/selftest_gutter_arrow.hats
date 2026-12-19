fun selftest_gutter_arrow(pf: !Ingress | r: !Rend): int = let
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 16)
    val aw = font_arrow_w(f, r)
    val colx = editor_colx(f, r, 0, 800, TEXT_COLUMNS_DEFAULT)
    val arr_x = arrow_pos_x(f, r, colx)
    val num_end = gutter_num_end_x(f, r, colx)
    val ok1 =
        if igt(aw, 0) andalso ilt(num_end, arr_x) then
            1
        else
            0
    val ok2 =
        if sum_below(arr_x, aw, colx) andalso gap_at_least(arr_x, num_end, 6) then
            1
        else
            0
    val ok =
        if native andalso ieq(ok1, 1) andalso ieq(ok2, 1) then
            1
        else
            0
    val () = font_free(f)
in
    ok
end

fun selftest_visual_wrap(pf: !Ingress | r: !Rend): int = let
    var doc: Doc = doc_open()
    val s = "Intro [[folder/nested/sub/note.md|Very Long Alias Title Here]] outro\n"
    val () =
        (let
            val n = strlen_of(s)
        in
            if strlen_fits(n) then
                doc_insert(doc, c_str_ptr(s), n)
            else
                ()
        end)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 16)
    var cache: Cache = cache_empty()
    var vault = buf_make(8)
    var scratch = buf_make(256)
    val h = prepare_document_layout(f, doc, cache, r, vault, 18, 800, ViewRead)
    var py: int = 0;
    var pa: int = 0
    val () = draw_nodes(
        f,
        r,
        doc,
        0,
        0,
        800,
        600,
        0LL,
        18,
        vault,
        cache,
        scratch,
        0,
        py,
        pa,
        ViewRead,
        TEXT_COLUMNS_DEFAULT
    )
    val ok = if native andalso h > 0LL then 1 else 0
    val () = cache_free(cache)
    val () = buf_free(vault)
    val () = buf_free(scratch)
    val () = font_free(f)
    val () = doc_free(doc)
in
    ok
end

fun selftest_error_render{nD1,tD1:nat}(f: !Font, r: !Rend, doc: !DocOf(nD1, tD1)): int = let
    var cache: Cache = cache_empty()
    var vault = buf_make(8)
    var scratch = buf_make(256)
    val h1 = prepare_document_layout(f, doc, cache, r, vault, 18, 800, ViewEdit)
    var py: int = 0;
    var pa: int = 0
    val () = draw_nodes(
        f,
        r,
        doc,
        0,
        0,
        800,
        600,
        0LL,
        18,
        vault,
        cache,
        scratch,
        0,
        py,
        pa,
        ViewEdit,
        TEXT_COLUMNS_DEFAULT
    )
    val h2 = prepare_document_layout(f, doc, cache, r, vault, 18, 800, ViewRead)
    val () = draw_nodes(
        f,
        r,
        doc,
        0,
        0,
        800,
        600,
        0LL,
        18,
        vault,
        cache,
        scratch,
        0,
        py,
        pa,
        ViewRead,
        TEXT_COLUMNS_DEFAULT
    )
    val ok = if h1 > 0LL andalso h2 > 0LL then 1 else 0
    val () = cache_free(cache)
    val () = buf_free(vault)
    val () = buf_free(scratch)
in
    ok
end

fun selftest_error_has_err{nD1,tD1:nat}(doc: !DocOf(nD1, tD1)): int = let
    val n = doc_nnodes(doc)
in
    if igt(n, 1) andalso iand(ast_style(doc, 1), STYLE_ERROR) != 0 then
        1
    else
        0
end

fun selftest_ast_error_tolerance(pf: !Ingress | r: !Rend): int = let
    var doc: Doc = doc_open()
    val s = "```\ncode\n`inline [[wiki $$math [link](url\n"
    val () =
        (let
            val n = strlen_of(s)
        in
            if strlen_fits(n) then
                doc_insert(doc, c_str_ptr(s), n)
            else
                ()
        end)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 16)
    val rend_ok = selftest_error_render(f, r, doc)
    val err_ok = selftest_error_has_err(doc)
    val () = font_free(f)
    val () = doc_free(doc)
in
    if native andalso ieq(rend_ok, 1) andalso ieq(err_ok, 1) then
        1
    else
        0
end

fun selftest_math_render{nD1,tD1:nat}(f: !Font, r: !Rend, doc: !DocOf(nD1, tD1)): int = let
    var cache: Cache = cache_empty()
    var vault = buf_make(8)
    var scratch = buf_make(256)
    val h1 = prepare_document_layout(f, doc, cache, r, vault, 18, 800, ViewRead)
    var py: int = 0;
    var pa: int = 0
    val () = draw_nodes(
        f,
        r,
        doc,
        0,
        0,
        800,
        600,
        0LL,
        18,
        vault,
        cache,
        scratch,
        0,
        py,
        pa,
        ViewRead,
        TEXT_COLUMNS_DEFAULT
    )
    val h2 = prepare_document_layout(f, doc, cache, r, vault, 18, 800, ViewEdit)
    val () = draw_nodes(
        f,
        r,
        doc,
        0,
        0,
        800,
        600,
        0LL,
        18,
        vault,
        cache,
        scratch,
        0,
        py,
        pa,
        ViewEdit,
        TEXT_COLUMNS_DEFAULT
    )
    val ok = if h1 > 0LL andalso h2 > 0LL then 1 else 0
    val () = cache_free(cache)
    val () = buf_free(vault)
    val () = buf_free(scratch)
in
    ok
end

fun selftest_math_visualizer(pf: !Ingress | r: !Rend): int = let
    var doc: Doc = doc_open()
    val s =
        "Math test\n\n$$ s = \\sqrt{ { \\Sigma (x_i - \\bar x)^2 } \\over n } $$\n\n$E = mc^2$ and $\\sqrt{a^2 + b^2}$\n"
    val () =
        (let
            val n = strlen_of(s)
        in
            if strlen_fits(n) then
                doc_insert(doc, c_str_ptr(s), n)
            else
                ()
        end)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 16)
    val rend_ok = selftest_math_render(f, r, doc)
    val () = font_free(f)
    val () = doc_free(doc)
in
    if native then rend_ok else 0
end

fun selftest_named_tab(tabs: Tabs, path: string, title: string): Tabs = let
    var document: Doc = doc_open()
    var path_buffer: Buf = buf_make(16)
    var title_buffer: Buf = buf_make(16)
    val () = buffer_append_string(path_buffer, path)
    val () = buffer_append_string(title_buffer, title)
in
    app_tabs_put(tabs_append(tabs, document, path_buffer, title_buffer, 0LL))
end

(* The first three bytes of a pane table, read after one capacity test. *)
fun first_three_in{c:nat}(b: &BufN(c) >> BufN(c2)): #[c2:nat] @(int, int, int) = let
    val () = bufn_reserve(b, 3)
in
    @(bufn_get(b, 0), bufn_get(b, 1), bufn_get(b, 2))
end

fun first_three(b: &Buf >> _): @(int, int, int) = let
    val () = buf_index_var(b)
    val r = first_three_in(b)
    val () = buf_unindex_var(b)
in
    r
end

(* One tree metadata row (depth 0, dir 1, text 0..3): four proven writes. *)
fun fill_session_row_in{c:nat}(m: &BufN(c) >> BufN(c2)): #[c2:nat] void = let
    val () = bufn_reserve(m, 16)
    val () = bufn_set32(m, 0, 0)
    val () = bufn_set32(m, 1, 1)
    val () = bufn_set32(m, 2, 0)
in
    bufn_set32(m, 3, 3)
end

fun fill_session_row(meta: &Buf >> _): void = let
    val () = buf_index_var(meta)
    val () = fill_session_row_in(meta)
in
    buf_unindex_var(meta)
end

fun selftest_tab_drag_split_reorder(): int = let
    val ts0 = selftest_named_tab(TNil(), "note1.md", "note1")
    val ts1 = app_tabs_put(tabs_clone_tab(ts0, 0))
    val l1 = tabs_len(ts1)
    val ts2 = selftest_named_tab(ts1, "note2.md", "note2")
    val l2 = tabs_len(ts2)
    val ts3 = tabs_move(ts2, 0, 2)
    val () = tabs_free(ts3)
    var tp = buf_make(4)
    val () = tab_pane_init_split(tp, 3, 1)
    val g3 = first_three(tp)
    val g0 = g3.0
    val g1 = g3.1
    val g2 = g3.2
    val p_ok = ieq(g0, 0) andalso ieq(g1, 1) andalso ieq(g2, 0)
    val () = buf_free(tp)
in
    if ieq(l1, 2) andalso ieq(l2, 3) andalso p_ok then
        1
    else
        0
end

fun selftest_md_and_dblclick(pf: !Ingress | r: !Rend): int = let
    var doc: Doc = doc_open()
    val s =
        "- madde\n* yildiz\n+ arti\n\\- kacis\n> alinti\n> [!NOTE] uyari\n`kod`\n| a | b |\n|---|---|\n"
    val () =
        (let
            val n = strlen_of(s)
        in
            if strlen_fits(n) then
                doc_insert(doc, c_str_ptr(s), n)
            else
                ()
        end)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 16)
    val rend_ok = selftest_error_render(f, r, doc)
    val () = doc_set_caret_move(doc, 0)
    val rend_raw_ok = selftest_error_render(f, r, doc)
    var p = buf_make(4)
    var t = buf_make(4)
    val ts0 = app_tabs_put(tabs_add(TNil(), doc, p, t))
    val ts1 = tabs_select_word_at(ts0, 0, 4)
    val dbl_ok = ieq(tabs_anchor(ts1, 0), 2) andalso ieq(tabs_caret(ts1, 0), 7)
    val () = tabs_free(ts1)
    val () = font_free(f)
in
    if native andalso ieq(rend_ok, 1) andalso ieq(rend_raw_ok, 1) andalso dbl_ok then
        1
    else
        0
end

fun selftest_flow_checks(pf: !Ingress | r: !Rend, root: string): int = let
    val rz_ok = selftest_img_resize(pf | r, root)
    val ext_ok = selftest_external_link()
    val pfx_ok = selftest_quote_prefix()
    val ga_ok = selftest_gutter_arrow(pf | r)
    val vw_ok = selftest_visual_wrap(pf | r)
    val err_ok = selftest_ast_error_tolerance(pf | r)
    val math_ok = selftest_math_visualizer(pf | r)
    val md_ok = selftest_md_and_dblclick(pf | r)
    val drag_ok = selftest_tab_drag_split_reorder()
in
    if ieq(rz_ok, 1)
        andalso ieq(ext_ok, 1)
        andalso ieq(pfx_ok, 1)
        andalso ieq(ga_ok, 1)
        andalso ieq(vw_ok, 1)
        andalso ieq(err_ok, 1)
        andalso ieq(math_ok, 1)
        andalso ieq(md_ok, 1)
        andalso ieq(drag_ok, 1)
    then
        1
    else
        0
end

fun selftest_flow(pf: !Ingress | r: !Rend, root: string): @(int, int, Doc, Cache, Buf, Buf) = let
    val f = font_open()
    val native = workspace_font_start(pf | f)
    var doc: Doc = doc_open()
    val text = "hello\n\n![](anth-t.png)\n\nworld\n"
    val () =
        (let
            val n = strlen_of(text)
        in
            if strlen_fits(n) then
                doc_insert(doc, c_str_ptr(text), n)
            else
                ()
        end)
    var cache: Cache = cache_empty()
    var vault = buf_make(8)
    val () = buffer_append_string(vault, root)
    var scratch = buf_make(256)
    val height = render_prepare(pf | f, doc, cache, r, vault, 18, 720, ViewEdit)
    val () = font_free(f)
    val ii = find_img(doc, 0)
    val @(iy, ih) = node_y_height(doc, ii)
    val checks = selftest_flow_checks(pf | r, root)
    val flow_ok =
        if native
            andalso ige(ii, 0)
            andalso igt(ih, 8)
            andalso height >= llint_add(llint_of_any_int(iy), llint_of_any_int(ih))
            andalso ieq(checks, 1)
        then
            1
        else
            0
in
    @(flow_ok, ih, doc, cache, vault, scratch)
end

fun selftest_pane_search(): bool = let
    var panes: Buf = buf_make(8)
    val () = buf_push(panes, 0)
    val () = buf_push(panes, 1)
    val () = buf_push(panes, 1)
    val first = tab_pane_find_first(panes, 1)
    val last_three = first_three(panes)
    val last = last_three.2
    val () = buf_free(panes)
in
    ieq(first, 1) andalso ieq(last, 1)
end

fun selftest_tabs(pf: !Ingress | d1: !Buf): int = let
    var docA: Doc = doc_open()
    val () = doc_insert(docA, c_str_ptr("[[b]]\n"), 6)
    val () = doc_set_caret_move(docA, 2)
    var ta = buf_make(4);
    var pa = buf_make(4)
    val tsA = app_tabs_put(tabs_add(TNil(), docA, pa, ta))
    var docB: Doc = doc_open()
    var tb = buf_make(4);
    var pb = buf_make(4)
    val tsB = app_tabs_put(tabs_add(tsA, docB, pb, tb))
    val n2 = tabs_len(tsB)
    val tsC = app_tabs_drop(pf | tsB, 1)
    val n1 = tabs_len(tsC)
    var kept: ClosedDocs = ClosedNone()
    val tsD = wiki_open(pf | tsC, 0, d1, kept)
    val nw = tabs_len(tsD)
    val tsE = wiki_open(pf | tsD, 0, d1, kept)
    val () = closed_docs_free(kept)
    val nw2 = tabs_len(tsE)
    val dedup_ok = (if ieq(nw2, 2) then 1 else 0)
    val () = tabs_free(tsE)
    val sp_ok = if selftest_pane_search() then 1 else 0
in
    (
        if ieq(n2, 2)
            andalso ieq(n1, 1)
            andalso ieq(nw, 2)
            andalso ieq(dedup_ok, 1)
            andalso ieq(sp_ok, 1)
        then
            1
        else
            0
    )
end

fun selftest_move_ops(pf: !Ingress | sub: !Buf, src: !Buf, dstp: !Buf): int = let
    val mv = ingress_rename(pf | buffer_c_string(src), buffer_c_string(dstp))
    val moved = ingress_exists(pf | buffer_c_string(dstp))
    val unlinked = ingress_unlink(pf | buffer_c_string(dstp))
    val () =
        if unlinked then
            ()
        else
            println!("event=selftest_cleanup status=failed reason=unlink_failed")
    val gone = ingress_exists(pf | buffer_c_string(dstp))
    val removed = ingress_rmdir(pf | buffer_c_string(sub))
    val () =
        if removed then
            ()
        else
            println!("event=selftest_cleanup status=failed reason=rmdir_failed")
in
    (
        if mv andalso moved andalso not(gone) then
            1
        else
            0
    )
end

fun selftest_session_check_tree(): int = let
    var meta = buf_make(16)
    var tree = buf_make(16)
    var open_dirs = buf_make(16)
    val () = buf_ensure(meta, 16)
    val () = fill_session_row(meta)
    val () = buffer_append_string(tree, "dir")
    val c0 = check_row_open(tree, meta, open_dirs, 0)
    val () = buffer_append_string(open_dirs, "dir\n")
    val c1 = check_row_open(tree, meta, open_dirs, 0)
    val () = buf_free(meta)
    val () = buf_free(tree)
    val () = buf_free(open_dirs)
in
    (if ieq(c0, 0) andalso ieq(c1, 1) then 1 else 0)
end
