(* The sidebar scrolls only as far as its content overflows: revealing a row that is already
   on the page, enlarging the window or closing a folder never leaves rows pushed off the
   top, and the scroll bars of the file tree and of the search results are not covered by
   the sidebar's resize handle. *)
macdef SCROLL_TEST_ROW_PIXELS = 32

fun selftest_scroll_note(pf: !Ingress | root: string, name: string): void = let
    val path = selftest_fixture_path(root, name)
    var body = buf_make(4)
    val () = buffer_append_string(body, "x\n")
    val _ = app_write_text(pf | path, body)
    val () = buf_free(body)
in
    buf_free(path)
end

fun selftest_scroll_dir(pf: !Ingress | root: string, name: string): void = let
    val path = selftest_fixture_path(root, name)
    val made = ingress_mkdir(pf | buffer_c_string(path))
    val () =
        if made then
            ()
        else
            println!("event=selftest_fixture status=failed reason=mkdir_failed")
in
    buf_free(path)
end

(* Rows: big, its ten notes, d1, d2, d3. *)
fun selftest_scroll_vault(pf: !Ingress | root: string): void = let
    val () = selftest_scroll_dir(pf | root, "scroll-vault")
    val () = selftest_scroll_dir(pf | root, "scroll-vault/big")
    val () = selftest_scroll_dir(pf | root, "scroll-vault/d1")
    val () = selftest_scroll_dir(pf | root, "scroll-vault/d2")
    val () = selftest_scroll_dir(pf | root, "scroll-vault/d3")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n01.md")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n02.md")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n03.md")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n04.md")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n05.md")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n06.md")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n07.md")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n08.md")
    val () = selftest_scroll_note(pf | root, "scroll-vault/big/n09.md")
in
    selftest_scroll_note(pf | root, "scroll-vault/big/n10.md")
end

fun selftest_scroll_state(pf: !Ingress | root: string): App_record = let
    val vault = selftest_fixture_path(root, "scroll-vault")
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
in
    app_record_make(
        vault,
        TNil(),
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

(* A window height whose tree area holds exactly n rows. *)
fun selftest_page{n:nat | n <= 20}(s: &App_record, n: int(n)): PxSumPos =
    arith_add(tree_top_y_of(s), arith_mul(n, SCROLL_TEST_ROW_PIXELS))

fun selftest_reveal(pf: !Ingress | s: &App_record >> _, rel: string): void = let
    var b = buf_make(32)
    val () = buffer_append_string(b, rel)
    val () = app_reveal_file_in_tree(pf | s, b)
in
    buf_free(b)
end

fun selftest_draw_tree{n:nat | n <= 20}(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    rows: int(n)
): void = let
    val h = selftest_page(s, rows)
    val () = s.last_h := h
in
    draw_sidebar_files(f, r, s, s.sidew, h)
end

(* The breadcrumb's reveal: nothing moves while everything fits; on a short page the row
   comes into view, and a row already in view moves nothing, nor does a rescan. *)
fun selftest_scroll_reveal(pf: !Ingress | s: &App_record >> _): bool = let
    val () = s.last_h := selftest_page(s, 20)
    val () = selftest_reveal(pf | s, "big/n05.md")
    val fits = ieq(s.treescroll, 0) andalso ige(s.sel, 0)
    val () = s.last_h := selftest_page(s, 5)
    val () = selftest_reveal(pf | s, "big/n08.md")
    val vi = tree_view_index_of_source(s, s.sel)
    val shown =
        igt(s.treescroll, 0) andalso ile(s.treescroll, vi) andalso ilt(vi, iadd(s.treescroll, 5))
    val before = s.treescroll
    val () = selftest_reveal(pf | s, "big/n07.md")
    val still = ieq(s.treescroll, before)
    val () = s.treedirty := On
    val () = ensure_tree_fresh(pf | s)
    val rescanned = ieq(s.treescroll, before)
    val () = println!(
        "event=sidebar_scroll_reveal fits=",
        fits,
        " shown=",
        shown,
        " still=",
        still,
        " rescanned=",
        rescanned
    )
in
    fits andalso shown andalso still andalso rescanned
end

(* A taller window and a closed folder both leave nothing above the page. *)
fun selftest_scroll_refit(pf: !Ingress | f: !Font, r: !Rend, s: &App_record >> _): bool = let
    val () = s.treescroll := 6
    val () = selftest_draw_tree(f, r, s, 20)
    val grown = ieq(s.treescroll, 0)
    val () = s.last_h := selftest_page(s, 5)
    val () = s.treescroll := 9
    val () = tree_toggle_source(pf | s, 0)
    val () = selftest_draw_tree(f, r, s, 5)
    val closed = ieq(s.treescroll, 0)
    val () = println!("event=sidebar_scroll_refit grown=", grown, " closed=", closed)
in
    grown andalso closed
end

(* With a scroll bar the resize handle starts at the sidebar's edge; without one it also
   takes the pixels inside the edge. Row 0 is the folder big, closed on entry. *)
fun selftest_scroll_handle(pf: !Ingress | s: &App_record >> _): bool = let
    val y = arith_add(tree_top_y_of(s), 10)
    val inside = arith_sub(s.sidew, 4)
    val () = s.last_h := selftest_page(s, 5)
    val fitting = side_split_hit(s, BtnLeft, inside, y)
    val () = tree_toggle_source(pf | s, 0)
    val barred = not(side_split_hit(s, BtnLeft, inside, y))
    val outside = side_split_hit(s, BtnLeft, arith_add(s.sidew, 3), y)
    val () = println!(
        "event=sidebar_scroll_handle fitting=",
        fitting,
        " barred=",
        barred,
        " outside=",
        outside
    )
in
    fitting andalso barred andalso outside
end

(* The settings window reaches a category's last line and no further, and a category that
   fits has no scroll range. *)
fun selftest_scroll_settings(f: !Font, r: !Rend, s: &App_record >> _): bool = let
    val () = s.settings_tab := SetShortcuts
    val () = s.settings_scroll := 100000
    val short = settings_geo(f, r, 800, 300)
    val () = settings_draw(f, r, short, s)
    val full = settings_content_h(f, r, short, s)
    val bottom = igt(full, short.ch) andalso ieq(s.settings_scroll, isub(full, short.ch))
    val () = s.settings_tab := SetSaving
    val () = settings_draw(f, r, settings_geo(f, r, 2400, 4000), s)
    val refit = ieq(s.settings_scroll, 0)
    val () = s.settings_tab := SetGeneral
    val () = println!("event=sidebar_scroll_settings bottom=", bottom, " refit=", refit)
in
    bottom andalso refit
end

(* A press on the search panel, as the sidebar routes it. *)
fun selftest_search_press(pf: !Ingress | s: &App_record >> _, x: Px, y: int): void = let
    val old = s.tabs
    val () = s.tabs := TNil()
    val next = handle_search_click(pf | s, old, x, y)
    val empty = s.tabs
    val () = s.tabs := next
in
    tabs_free(empty)
end

(* Results that overflow have a scroll bar: a press at its end goes to the last result
   without opening one, a drag follows the pointer, and the resize handle leaves it alone. *)
fun selftest_scroll_results_bar(pf: !Ingress | f: !Font, r: !Rend, s: &App_record >> _): bool = let
    val () = s.last_h := 600
    val () = draw_sidebar_search(f, r, s, s.sidew, 600)
    val g = s.search_layout
    val over = igt(search_visible_count(s.hmeta, s.ixq), g.rows) andalso igt(g.rows, 0)
    val x = arith_sub(s.sidew, 4)
    val handle =
        not(side_split_hit(s, BtnLeft, x, arith_add(g.resultsTop, 10)))
            andalso side_split_hit(s, BtnLeft, x, arith_add(s.tb_h, 2))
    val () = selftest_search_press(pf | s, x, 599)
    val ended =
        ieq(s.hscroll, arith_sub(search_visible_count(s.hmeta, s.ixq), g.rows))
            andalso ilt(s.jump_line, 0)
    val () = motion_drag(pf | s, f, r, x, g.resultsTop, 800)
    val dragged = ieq(s.hscroll, 0)
    val () = s.drag := DragNone
    val () = println!(
        "event=sidebar_scroll_results over=",
        over,
        " handle=",
        handle,
        " ended=",
        ended,
        " dragged=",
        dragged
    )
in
    over andalso handle andalso ended andalso dragged
end

(* Without results there is no bar, and the handle takes both sides of the edge again. *)
fun selftest_scroll_results_none(pf: !Ingress | s: &App_record >> _): bool = let
    val finished = selftest_search_query(pf | s, SEARCH_SCOPE_DOCUMENT, "absent")
    val free =
        side_split_hit(s, BtnLeft, arith_sub(s.sidew, 4), arith_add(s.search_layout.resultsTop, 10))
    val () = println!("event=sidebar_scroll_results_none finished=", finished, " free=", free)
in
    finished andalso free
end

fun selftest_scroll_search(pf: !Ingress | f: !Font, r: !Rend, root: string): bool = let
    var s: App_record = selftest_search_state(pf | root)
    val found = selftest_search_query(pf | s, SEARCH_SCOPE_DOCUMENT, "plain")
    val bar = selftest_scroll_results_bar(pf | f, r, s)
    val none = selftest_scroll_results_none(pf | s)
    val path = selftest_fixture_path(root, "search-jobs.md")
    val removed = ingress_unlink(pf | buf_cstr(path))
    val () = buf_free(path)
    val () = selftest_search_release(s)
in
    found andalso bar andalso none andalso removed
end

fun selftest_sidebar_scroll(pf: !Ingress | r: !Rend, root: string): int = let
    val () = selftest_scroll_vault(pf | root)
    var s: App_record = selftest_scroll_state(pf | root)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 18)
    val () = rend_begin(r, 800, 600)
    val reveal = selftest_scroll_reveal(pf | s)
    val refit = selftest_scroll_refit(pf | f, r, s)
    val handle = selftest_scroll_handle(pf | s)
    val settings = selftest_scroll_settings(f, r, s)
    val results = selftest_scroll_search(pf | f, r, root)
    val () = font_free(f)
    val () = selftest_search_release(s)
in
    if native andalso reveal andalso refit andalso handle andalso settings andalso results then
        1
    else
        0
end
