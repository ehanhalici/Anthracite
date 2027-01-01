(* The sidebar scrolls only as far as its content overflows: revealing a row that is already
   on the page, enlarging the window or closing a folder never leaves rows pushed off the
   top, and the scroll bars of the file tree and of the search results are not covered by
   the sidebar's resize handle. *)
macdef SCROLL_TEST_ROW_PIXELS = 32

fun selftest_scroll_note(pf: !Ingress | root: string, name: string): void = let
    val path = need_path_in(root, name)
    var body = buf_make(4)
    val () = buffer_append_string(body, "x\n")
    (* why: a note that was not written shows in the rows the scroll checks count *)
    val _ = app_write_text(pf | path, body)
    val () = buf_free(body)
in
    buf_free(path)
end

fun selftest_scroll_dir(pf: !Ingress | root: string, name: string): void = let
    val path = need_path_in(root, name)
    val made = ingress_told("selftest", ingress_mkdir(pf | buffer_c_string(path)))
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
    val vault = need_path_in(root, "scroll-vault")
in
    selftest_app_make(pf | vault, TNil(), ViewEdit())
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
    val fits = s.treescroll = 0 andalso s.sel >= 0
    val () = s.last_h := selftest_page(s, 5)
    val () = selftest_reveal(pf | s, "big/n08.md")
    val vi = tree_view_index_of_source(s, s.sel)
    val shown = s.treescroll > 0 andalso s.treescroll <= vi andalso vi < arith_add(s.treescroll, 5)
    val before = s.treescroll
    val () = selftest_reveal(pf | s, "big/n07.md")
    val still = s.treescroll = before
    val () = s.treedirty := On
    val () = ensure_tree_fresh(pf | s)
    val rescanned = s.treescroll = before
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
    val grown = s.treescroll = 0
    val () = s.last_h := selftest_page(s, 5)
    val () = s.treescroll := 9
    val () = tree_toggle_source(pf | s, 0)
    val () = selftest_draw_tree(f, r, s, 5)
    val closed = s.treescroll = 0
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
    val bottom = full > short.ch andalso s.settings_scroll = arith_sub(full, short.ch)
    val () = s.settings_tab := SetSaving
    val () = settings_draw(f, r, settings_geo(f, r, 2400, 4000), s)
    val refit = s.settings_scroll = 0
    val () = s.settings_tab := SetGeneral
    val () = println!("event=sidebar_scroll_settings bottom=", bottom, " refit=", refit)
in
    bottom andalso refit
end

(* The settings window's bar acts as the document's: a press on the thumb keeps the scroll and
   the offset it was grabbed at, a drag then follows with that offset, and a press beside the
   thumb centres it on the pointer. *)
fun selftest_scroll_settings_bar(pf: !Ingress | f: !Font, r: !Rend, s: &App_record >> _): bool = let
    val () = s.settings_tab := SetShortcuts
    (* the geometry the window's own handlers measure with *)
    val () = font_set_px(f, settings_font_px(s, 800, 300))
    val g = settings_geo(f, r, 800, 300)
    val track = settings_scroll_track(f, r, g, s)
    (* the largest scroll the track allows; a content shorter than the page has none *)
    val visible = llint_of_int(g.ch)
    val scrolls = visible < track.total
    val mid = (
        if not(scrolls) then
            0
        else
            int_of_llint(llint_ndiv(llint_sub(track.total, visible), 2LL))
    ): WindowH
    val () = s.settings_scroll := mid
    val thumb = scrollbar_thumb(track, llint_of_any_int(mid))
    val x = arith_sub(arith_add(g.mx, g.dw), 2)
    val ty = arith_add(track.top, thumb.off)
    val () = settings_press_content(pf | s, f, r, g, x, selftest_px(arith_add(ty, 3), 0))
    val kept = s.settings_scroll = mid andalso s.scroll_drag_grab_y = 3
    val dragged = selftest_px(arith_add(ty, 13), 0)
    val () = settings_drag(f, r, s, x, dragged, 800, 300)
    val followed = s.settings_scroll = list_drag(track, dragged, 3) andalso s.settings_scroll > mid
    val () = s.drag := DragNone
    val () = settings_press_content(pf | s, f, r, g, x, g.cy)
    val jumped = s.settings_scroll = 0 andalso s.scroll_drag_grab_y = px_half(thumb.len)
    val () = s.drag := DragNone
    val () = s.settings_scroll := 0
    val () = font_set_px(f, s.fontpx)
    val () = println!(
        "event=sidebar_scroll_settings_bar kept=",
        kept,
        " followed=",
        followed,
        " jumped=",
        jumped
    )
in
    scrolls andalso kept andalso followed andalso jumped
end

(* Forty-eight changed lines in all, so the merge's layout overflows a short window. *)
fun selftest_merge_text(b: &Buf >> _, tag: string): void = let
    val () = buffer_append_string(b, tag)
    val () = buffer_append_string(b, " one\n\n")
    val () = buffer_append_string(b, "keep a\n\n")
    val () = buffer_append_string(b, tag)
    val () = buffer_append_string(b, " two\n\n")
    val () = buffer_append_string(b, "keep b\n\n")
    val () = buffer_append_string(b, tag)
    val () = buffer_append_string(b, " three\n\n")
    val () = buffer_append_string(b, "keep c\n\n")
    val () = buffer_append_string(b, tag)
    val () = buffer_append_string(b, " four\n\n")
    val () = buffer_append_string(b, "keep d\n\n")
    val () = buffer_append_string(b, tag)
    val () = buffer_append_string(b, " five\n\n")
    val () = buffer_append_string(b, "keep e\n\n")
    val () = buffer_append_string(b, tag)
in
    buffer_append_string(b, " six\n")
end

fun selftest_merge_scroll_set(s: &App_record >> _, v: WindowH): void =
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(_, _, scroll, _, _, _) => let
            val () = scroll := v
            prval () = fold@(s.merge)
        in
        end

(* The merge window's scroll and the height of its layout; both stay as they were when none is open. *)
fun selftest_merge_state(
    s: &App_record >> _,
    out_scroll: &WindowH >> _,
    out_total: &WindowH >> _
): void =
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(_, _, scroll, _, _, total) => let
            val () = out_scroll := scroll
            val () = out_total := total
            prval () = fold@(s.merge)
        in
        end

(* A layout is cut at 2^30 pixels: rows, places and the scroll stop there instead of overflowing,
   below it they are exact, and the next drawing brings the scroll back to the layout's end. *)
fun selftest_merge_cut(f: !Font, r: !Rend, g: MergeGeo, s: &App_record >> _): bool = let
    val rows =
        merge_rows_add(1073741823, 4096) = 1073741824
            andalso merge_rows_add(1073737728, 4095) = 1073741823
    val places =
        merge_place_after(1073741824, 1073741824) = 1073741824
            andalso merge_place_after(1073741800, 23) = 1073741823
    var scroll: WindowH = 0
    var total: WindowH = 0
    val () = selftest_merge_scroll_set(s, 1073741800)
    val () = merge_scroll_by(s, MERGE_SCROLL_STEP)
    val () = selftest_merge_state(s, scroll, total)
    val stopped = scroll = 1073741824
    val () = merge_relayout(f, r, g, s)
    val () = selftest_merge_state(s, scroll, total)
    val ended = scroll = arith_sub(total, g.body_h)
    val () = println!(
        "event=merge_cut rows=",
        rows,
        " places=",
        places,
        " stopped=",
        stopped,
        " ended=",
        ended
    )
in
    rows andalso places andalso stopped andalso ended
end

(* The merge window's bar: a press on the thumb leaves the scroll, a press beside it brings the
   thumb to the pointer. *)
fun selftest_scroll_merge_bar(f: !Font, r: !Rend, s: &App_record >> _): bool = let
    var base = buf_make(64)
    var ours = buf_make(64)
    var theirs = buf_make(64)
    val () = selftest_merge_text(base, "base")
    val () = selftest_merge_text(ours, "ours")
    val () = selftest_merge_text(theirs, "theirs")
    var path = buf_make(8)
    val () = buffer_append_string(path, "m.md")
    val () = merge_open_window(s, path, base, ours, theirs)
    val () = buf_free(path)
    val g = merge_geo(f, r, 800, 300, 3)
    val () = merge_relayout(f, r, g, s)
    val cut = selftest_merge_cut(f, r, g, s)
    var sc0: WindowH = 0
    var total: WindowH = 0
    val () = selftest_merge_state(s, sc0, total)
    val extent = llint_of_any_int(total)
    val track = @{top = g.body_y, track_h = g.body_h, total = extent, vis = g.body_h}: ListTrack
    val max_sc = max(0, arith_sub(total, g.body_h))
    val mid = min(total, quotient(max_sc, 2))
    val () = selftest_merge_scroll_set(s, mid)
    val thumb = scrollbar_thumb(track, llint_of_any_int(mid))
    val () = merge_track_press(g, s, selftest_px(arith_add(arith_add(g.body_y, thumb.off), 3), 0))
    val () = selftest_merge_state(s, sc0, total)
    val kept = sc0 = mid
    val () = merge_track_press(g, s, g.body_y)
    val () = selftest_merge_state(s, sc0, total)
    val jumped = sc0 = 0
    val () = merge_close(s)
    val () = println!("event=sidebar_scroll_merge_bar kept=", kept, " jumped=", jumped)
in
    cut andalso max_sc > 0 andalso kept andalso jumped
end

(* A press on the search panel, as the sidebar routes it. *)
fun selftest_search_press(pf: !Ingress | s: &App_record >> _, x: Px, y: DragPos): void = let
    val old = s.tabs
    val () = s.tabs := TNil()
    val next = handle_search_click(pf | s, old, x, y)
    val empty = s.tabs
    val () = s.tabs := next
in
    pending_work_publish(tabs_free(empty))
end

(* Under a finger the results go by pixels: back to the top, and on until the last one ends with the page. *)
fun selftest_results_pulled(f: !Font, r: !Rend, s: &App_record >> _): bool = let
    val () = s.narrow := On
    val () = s.hscroll := 0
    val () = draw_sidebar_search(f, r, s, s.sidew, 600)
    val g = s.search_layout
    val tall = g.rowHeight
    val near = min(3000, arith_add(tall, 5))
    val () = search_pulled(s, near, 600)
    val on = s.hscroll = 1 andalso search_past_px(s) = 5
    val under =
        search_view_at(s, arith_add(min(600, g.resultsTop), arith_sub(min(600, tall), 5))) = 2
    val () = search_pulled(s, ~6, 600)
    val back = s.hscroll = 0 andalso search_past_px(s) = arith_sub(tall, 1)
    val total = search_visible_count(s.hmeta, s.ixq)
    (* one pull is at most so long: from near the end, and from near the top *)
    val () = s.hscroll := max(0, arith_sub(total, arith_add(g.rows, 2)))
    val () = search_pulled(s, 3000, 600)
    val end_y = min(600, side_end(s, 600))
    (* the page's last pixel is the last result's, and the next one is no result's *)
    val ends =
        search_view_at(s, arith_sub(end_y, 1)) = arith_sub(total, 1)
            andalso search_view_at(s, end_y) = total
    val () = s.hscroll := 2
    val () = search_pulled(s, ~3000, 600)
    val top = s.hscroll = 0 andalso search_past_px(s) = 0
    val () = s.narrow := Off
    val () = println!(
        "event=search_pulled on=",
        on,
        " under=",
        under,
        " back=",
        back,
        " ends=",
        ends,
        " top=",
        top
    )
in
    on andalso under andalso back andalso ends andalso top
end

(* Results that overflow have a scroll bar: a press at its end goes to the last result
   without opening one, a drag follows the pointer, and the resize handle leaves it alone. *)
fun selftest_scroll_results_bar(pf: !Ingress | f: !Font, r: !Rend, s: &App_record >> _): bool = let
    val () = s.last_h := 600
    val () = draw_sidebar_search(f, r, s, s.sidew, 600)
    val g = s.search_layout
    val over = search_visible_count(s.hmeta, s.ixq) > g.rows andalso g.rows > 0
    val x = arith_sub(s.sidew, 4)
    val handle =
        not(side_split_hit(s, BtnLeft, x, arith_add(g.resultsTop, 10)))
            andalso side_split_hit(s, BtnLeft, x, arith_add(s.tb_h, 2))
    val () = selftest_search_press(pf | s, x, 599)
    val ended =
        s.hscroll = arith_sub(search_visible_count(s.hmeta, s.ixq), g.rows) andalso s.jump_line < 0
    val () = motion_drag(pf | s, f, r, x, g.resultsTop, 800)
    val dragged = s.hscroll = 0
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
    over andalso handle andalso ended andalso dragged andalso selftest_results_pulled(f, r, s)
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

(* A modal window holds what is behind it. The wheel over the vault picker (it has no list that
   scrolls) moves neither the sidebar nor the page, and the pointer over the panes does not move
   the focus under the merge window. *)
fun selftest_modal_notch(x: Px, y: Px): Pointer =
    @{btn = BtnWheelDown, x = x, y = y, mods = @{ctrl = false, shift = false, alt = false}}

fun selftest_modal_prepare(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = s.last_h := 250
            val () = s.treescroll := 0
            val () = s.split := On
            val () = s.focus := Off
        in
            fold@(a)
        end

fun selftest_modal_flags(a: !App, settings: Toggle, vault: Toggle): void =
    case+ a of
    | @APP(s) => let
            val () = s.settings_open := settings
            val () = s.vault_select := vault
        in
            fold@(a)
        end

fun selftest_modal_merge_open(a: !App): void =
    case+ a of
    | @APP(s) => let
            var base = buf_make(64)
            var ours = buf_make(64)
            var theirs = buf_make(64)
            val () = selftest_merge_text(base, "base")
            val () = selftest_merge_text(ours, "ours")
            val () = selftest_merge_text(theirs, "theirs")
            var path = buf_make(8)
            val () = buffer_append_string(path, "m.md")
            val () = merge_open_window(s, path, base, ours, theirs)
            val () = buf_free(path)
        in
            fold@(a)
        end

fun selftest_modal_merge_close(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = merge_close(s)
        in
            fold@(a)
        end

fun selftest_modal_tree_scroll(a: !App): TreeRows =
    case+ a of
    | @APP(s) => let
            val v = s.treescroll
        in
            fold@(a);
            v
        end

fun selftest_modal_focus_right(a: !App): bool =
    case+ a of
    | @APP(s) => let
            val v = is_on(s.focus)
        in
            fold@(a);
            v
        end

fun selftest_modal_rest_seen(rest: MotionRest): void =
    case+ rest of
    | MotionDone() => ()
    | MotionMenu() => ()
    | MotionDrag() => ()

(* A wheel notch over the sidebar's list, then the pointer over the right pane, from a fresh
   scroll and focus; true when the sidebar moved / the focus followed the pointer. *)
fun selftest_modal_probe(pf: !Ingress | a: !App): @(bool, bool) = let
    val () = selftest_modal_prepare(a)
    val () = app_wheel(pf | a, selftest_modal_notch(10, 200), 250)
    val moved = selftest_modal_tree_scroll(a) > 0
    val rest = app_motion(
        pf | a,
        @{x = 700, y = 100, mods = @{ctrl = false, shift = false, alt = false}},
        800
    )
    val () = selftest_modal_rest_seen(rest)
in
    @(moved, selftest_modal_focus_right(a))
end

fun selftest_modal_run(pf: !Ingress | a: !App): bool = let
    val () = selftest_modal_flags(a, Off, Off)
    val @(free_wheel, free_focus) = selftest_modal_probe(pf | a)
    val () = selftest_modal_flags(a, Off, On)
    val @(vault_wheel, vault_focus) = selftest_modal_probe(pf | a)
    val () = selftest_modal_flags(a, On, Off)
    val @(set_wheel, set_focus) = selftest_modal_probe(pf | a)
    val () = selftest_modal_flags(a, Off, Off)
    val () = selftest_modal_merge_open(a)
    val @(merge_wheel, merge_focus) = selftest_modal_probe(pf | a)
    val () = selftest_modal_merge_close(a)
    val () = println!(
        "event=modal_hold free=",
        free_wheel,
        "/",
        free_focus,
        " vault=",
        vault_wheel,
        "/",
        vault_focus,
        " settings=",
        set_wheel,
        "/",
        set_focus,
        " merge=",
        merge_wheel,
        "/",
        merge_focus
    )
in
    free_wheel
        andalso free_focus
        andalso not(vault_wheel)
        andalso not(vault_focus)
        andalso not(set_wheel)
        andalso not(set_focus)
        andalso not(merge_wheel)
        andalso not(merge_focus)
end

fun selftest_modal_hold(pf: !Ingress | state: App_record): @(App_record, bool) = let
    var app = APP(state)
    val ok = selftest_modal_run(pf | app)
    val+ ~APP(s) = app
in
    @(s, ok)
end

fun selftest_scroll_search(pf: !Ingress | f: !Font, r: !Rend, root: string): bool = let
    var s: App_record = selftest_search_state(pf | root)
    val found = selftest_search_query(pf | s, SEARCH_SCOPE_DOCUMENT, "plain")
    val bar = selftest_scroll_results_bar(pf | f, r, s)
    val none = selftest_scroll_results_none(pf | s)
    val path = need_path_in(root, "search-jobs.md")
    val removed = ingress_told("selftest", ingress_unlink(pf | buf_cstr(path)))
    val () = buf_free(path)
    val () = selftest_search_release(s)
in
    found andalso bar andalso none andalso removed
end

fun selftest_sidebar_scroll(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    val () = selftest_scroll_vault(pf | root)
    var s: App_record = selftest_scroll_state(pf | root)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    val () = font_set_px(f, 18)
    val () = rend_begin(r, 800, 600)
    val reveal = selftest_scroll_reveal(pf | s)
    val refit = selftest_scroll_refit(pf | f, r, s)
    val handle = selftest_scroll_handle(pf | s)
    val settings = selftest_scroll_settings(f, r, s)
    val settings_bar = selftest_scroll_settings_bar(pf | f, r, s)
    val merge_bar = selftest_scroll_merge_bar(f, r, s)
    val results = selftest_scroll_search(pf | f, r, root)
    val () = font_close(f, r)
    val @(s2, modal) = selftest_modal_hold(pf | s)
    val () = selftest_search_release(s2)
in
    if native
        andalso reveal
        andalso refit
        andalso handle
        andalso settings
        andalso settings_bar
        andalso merge_bar
        andalso results
        andalso modal
    then
        1
    else
        0
end
