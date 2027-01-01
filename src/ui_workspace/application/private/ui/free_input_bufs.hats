fun free_input_bufs(
    clip: Buf,
    promptb: Buf,
    query: Buf,
    tree: Buf,
    tmeta: Buf,
    topen: Buf
): void = let
    val () = buf_free(clip)
    val () = buf_free(promptb)
    val () = buf_free(query)
    val () = buf_free(tree)
    val () = buf_free(tmeta)
in
    buf_free(topen)
end

fun free_search_bufs(hits: Buf, hmeta: Buf, scratch: Buf, imgpath: Buf): void = let
    val () = buf_free(hits)
    val () = buf_free(hmeta)
    val () = buf_free(scratch)
    val () = buf_free(imgpath)
in
end

fun free_index_bufs(ixf: IxFiles, ixp: Buf, ixq: Buf, hjump: Buf): void = let
    val () = ix_files_free(ixf)
    val () = buf_free(ixp)
    val () = buf_free(ixq)
    val () = buf_free(hjump)
in
end

fun free_app_state(
    vault: Buf,
    ts2: Tabs,
    cache: Cache,
    closed: ClosedDocs,
    vpaths: Buf,
    vnames: Buf,
    vmeta: Buf,
    tab_pane: Buf,
    open_dirs: Buf
): void = let
    val () = buf_free(vault)
    val () = pending_work_publish(closed_docs_free(closed))
    val () = pending_work_publish(tabs_free(ts2))
    val () = pending_work_publish(cache_free(cache))
    val () = buf_free(vpaths)
    val () = buf_free(vnames)
    val () = buf_free(tab_pane)
    val () = buf_free(open_dirs)
in
    buf_free(vmeta)
end

implement app_free(pf | a) = let
    var app_val = a
    val () =
        case+ app_val of
        | @APP(s) => let
                val () = sync_open_dirs_from_tree(s)
                val () = sync_tab_pane(s.tab_pane, tabs_len(s.tabs))
                (* the choices wait with the session, which is written below in any case *)
                val () =
                    if s.session_due > 0LL then
                        save_app_prefs(pf | s)
                    else
                        ()
            in
                fold@(app_val)
            end
    val+ ~APP(s) = app_val
    val () = literal_pattern_release(s.search_pattern)
    (* no frame shows it any more: the log has a line for what it would say *)
    var notice: Buf = s.notice
    val () = app_save_everything(pf | notice, s.tabs, s.vault)
    val ts2 = app_tabs_flush_paths(pf | notice, s.tabs, s.vault)
    (* what is remembered of the layout is the wide one's *)
    val wide = (
        if is_on(s.narrow) then
            s.wide
        else
            @{side = s.side, sidew = s.sidew, split = s.split}
    ): WideKept
    val side_open = (if is_side_none(wide.side) then Off else On): Toggle
    val () = save_session_impl(
        pf | s.vault,
        s.fontpx,
        s.doc_fontpx,
        s.viewmode,
        wide.split,
        s.active,
        s.righti,
        side_open,
        wide.sidew,
        s.tab_pane,
        s.open_dirs,
        ts2
    )
    val () = free_input_bufs(s.clip, s.promptb, s.query, s.tree, s.tmeta, s.topen)
    val () = free_search_bufs(s.hits, s.hmeta, s.scratch, s.imgpath)
    val () = free_index_bufs(s.ixf, s.ixp, s.ixq, s.hjump)
    val () = tab_hist_free(s.tab_hists)
    val () = keymap_free(s.keymap)
    val () = buf_free(notice)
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
in
    free_app_state(
        s.vault,
        ts2,
        s.cache,
        s.closed,
        s.vpaths,
        s.vnames,
        s.vmeta,
        s.tab_pane,
        s.open_dirs
    )
end

fun pane_of(sfocus: Toggle, active: TabIx, righti: TabIx): TabIx =
    if is_off(sfocus) then active else righti

fun tree_open_code(state: Toggle): natLte(1) =
    case+ state of
    | Off() => 0
    | On() => 1

(* The line of lines that starts at cur (up to the next newline or the end) compared with p; the
   walk moves cur past that newline (the measure n - cur). *)
fun is_in_lines_run{c,n:nat | c <= n; n <= SZ_MAX} .<n-c>. (
    lines: !Buf,
    p: !Buf,
    cur: int(c),
    n: int(n)
): bool =
    if cur >= n then
        false
    else let
        val lf = buf_find_byte(lines, cur, n, CHAR_LF)
        val e = (if lf >= 0 then lf else n): [e:int | c <= e; e <= n] int(e)
        val len = arith_sub(e, cur)
        val plen = buf_len(p)
        val matches = len = plen andalso buf_range_eq(lines, cur, p, 0, len)
    in
        if matches then
            true
        else if e < n then
            is_in_lines_run(lines, p, arith_add(e, 1), n)
        else
            false
    end

fun is_in_lines(lines: !Buf, p: !Buf): bool = is_in_lines_run(lines, p, 0, buf_len(lines))

fun check_row_open(tree: !Buf, meta: &Buf >> _, open_dirs: !Buf, i: Nat): natLte(1) =
    if not(is_dir_mark(meta_dir(meta, i), DirYes) andalso buf_len(open_dirs) > 0) then
        0
    else let
        var tmp = buf_make(CHECK_ROW_OPEN_TMP_INITIAL_BYTES)
        val () = tree_path_of(tree, meta, i, tmp)
        val is_open = is_in_lines(open_dirs, tmp)
        val () = buf_free(tmp)
    in
        if is_open then 1 else 0
    end

(* Row n - rem and the rows after it (the measure rem). *)
fun tree_open_defaults_m{rem,n:nat | rem <= n} .<rem>. (
    tree: !Buf,
    meta: &Buf >> _,
    open_dirs: !Buf,
    open_rows: &Buf >> Buf,
    rem: int(rem),
    n: int(n)
): void =
    if rem > 0 then let
        val code = check_row_open(tree, meta, open_dirs, arith_sub(n, rem))
    in
        buffer_push_byte(open_rows, code);
        tree_open_defaults_m(tree, meta, open_dirs, open_rows, arith_sub(rem, 1), n)
    end else
        buffer_preserve(open_rows)

fun tree_open_defaults(
    tree: !Buf,
    meta: &Buf >> _,
    open_dirs: !Buf,
    open_rows: &Buf >> Buf,
    n: TreeRows
): void = tree_open_defaults_m(tree, meta, open_dirs, open_rows, n, n)

(* Open state of tree row `row`: one code byte per row; a row beyond the table is
   closed (explicit), the read is proven by bufn_len <= capacity. *)
fun tree_open_at_in{c:nat}(b: !BufN(c), row: TreeSource): Toggle =
    if row < 0 then
        Off
    else if row < bufn_len(b) then
        toggle_of(bufn_get(b, row) = tree_open_code(On))
    else
        Off

fun tree_row_open_state(s: &App_record, row: TreeSource): Toggle = let
    val () = buf_index_var(s.topen)
    val v = tree_open_at_in(s.topen, row)
    val () = buf_unindex_var(s.topen)
in
    v
end

(* The lines of a row's name: one where they are not counted yet. *)
fun tree_lines_at_in{c:nat}(b: !BufN(c), row: TreeSource): TreeLines =
    if row < 0 then
        1
    else if row < bufn_len(b) then
        max(1, min(TREE_LINES_MAX, bufn_get(b, row)))
    else
        1

fun tree_row_lines(s: &App_record, row: TreeSource): TreeLines =
    if is_off(s.narrow) then
        1
    else let
        val () = buf_index_var(s.tree_lines)
        val v = tree_lines_at_in(s.tree_lines, row)
        val () = buf_unindex_var(s.tree_lines)
    in
        v
    end

fun tree_row_tall(s: &App_record, row: TreeSource): TreeTall = let
    val more = arith_sub(tree_row_lines(s, row), 1)
    val (pf | tall) = arith_mul_bounded{TREE_LINES_MAX,TREE_LINE_MOST}(more, s.tree_fit.line)
    prval () = mul_nat_nat_nat(pf)
in
    arith_add(tree_row_h(s), tall)
end

fun tree_open_put_in{c:nat}(b: !BufN(c), row: TreeSource, state: Toggle): void =
    if row < 0 then
        ()
    else if row < bufn_len(b) then
        bufn_set(b, row, tree_open_code(state))
    else
        ()

fun tree_open_put(s: &App_record >> _, row: TreeSource, state: Toggle): void = let
    val () = s.tree_seen_n := ~1
    val () = buf_index_var(s.topen)
    val () = tree_open_put_in(s.topen, row, state)
in
    buf_unindex_var(s.topen)
end

fun tree_row_is_open(s: &App_record, row: TreeSource): bool =
    is_dir_mark(meta_dir(s.tmeta, row), DirYes) andalso is_on(tree_row_open_state(s, row))

(* The depth whose rows below are hidden (a closed folder's), ~1 when none are. *)
typedef HiddenDepth = [d:int | ~1 <= d; d <= TREE_DEPTH_MAX] int(d)

fun tree_row_hidden(depth: TreeDepth, hidden_depth: HiddenDepth): bool =
    hidden_depth >= 0 andalso depth > hidden_depth

fun tree_next_hidden(
    s: &App_record,
    row: TreeSource,
    depth: TreeDepth,
    hidden_depth: HiddenDepth
): HiddenDepth =
    if tree_row_is_open(s, row) then
        hidden_depth
    else if is_dir_mark(meta_dir(s.tmeta, row), DirYes) then
        depth
    else
        hidden_depth

#define TREE_ROWS_MOST 4000

(* Row n - rem and the rows after it (the measure rem): those shown go to seen, after the visible that are there. *)
fun tree_seen_from{rem,n,v,c:nat | rem + v <= n; n <= TREE_ROWS_MAX; 4 * n <= c} .<rem>. (
    s: &App_record,
    seen: !BufN(c),
    visible: int(v),
    hidden_depth: HiddenDepth,
    rem: int(rem),
    n: int(n)
): TreeRows =
    if rem = 0 then
        visible
    else let
        val source = arith_sub(n, rem)
        val @{found = found, depth = depth} = meta_depth(s.tmeta, source)
    in
        if not(found) then
            (* The table ends before the row count says: no further visible row. *)
            visible
        else if tree_row_hidden(depth, hidden_depth) then
            tree_seen_from(s, seen, visible, hidden_depth, arith_sub(rem, 1), n)
        else let
            val () = bufn_set32(seen, visible, source)
            val hidden = tree_next_hidden(s, source, depth, ~1)
        in
            tree_seen_from(s, seen, arith_add(visible, 1), hidden, arith_sub(rem, 1), n)
        end
    end

(* The rows shown are known from here on. They are asked for many times in a frame, and a walk over all rows each time
   took longer than to draw them. *)
fun tree_seen_ready(s: &App_record): TreeRows = let
    val known = s.tree_seen_n
in
    if known >= 0 then
        known
    else let
        val n = s.tn
        val seen = bufn_make(arith_add(arith_mul(4, n), 4))
        val count = tree_seen_from(s, seen, 0, ~1, n, n)
        val () = bufn_set_len(seen, arith_mul(4, min(n, count)))
        val () = buf_free(s.tree_seen)
        val () = s.tree_seen := buf_index_close(seen)
        val () = s.tree_seen_n := count
    in
        count
    end
end

fun tree_seen_get{c,v:nat | v <= TREE_ROWS_MAX}(seen: !BufN(c), v: int(v)): TreeSource =
    if 4 * v + 4 <= bufn_len(seen) then let
        val row = bufn_get32(seen, v)
    in
        if row < 0 then
            ~1
        else if row >= TREE_ROWS_MOST then
            ~1
        else
            row
    end else
        ~1

fun tree_source_for_view(s: &App_record, wanted: Int): TreeSource = let
    val count = tree_seen_ready(s)
in
    if wanted < 0 then
        ~1
    else if wanted >= count then
        ~1
    else let
        val () = buf_index_var(s.tree_seen)
        val row = tree_seen_get(s.tree_seen, wanted)
        val () = buf_unindex_var(s.tree_seen)
    in
        row
    end
end

fun tree_visible_count(s: &App_record): TreeRows = tree_seen_ready(s)

(* ---- The tree's scroll -----------------------------------------------------------

   One rule: only what overflows the page scrolls (h is the window height). The scroll is
   bounded wherever the tree is drawn or moved, so a closed folder, a taller window or a
   new list never leaves rows above the page; it moves otherwise only when the user scrolls
   or a row has to be brought into view. *)

(* Rows with a height have a row: the height of none is 0. *)
prfn tree_page_holds{q,h,p:int | q >= 0; p > 0}(pf: MUL(q, h, p)): [q >= 1] void = let
    prval pnone = mul_make{0,h}()
in
    sif q >= 1 then
        ()
    else let
        prval () = mul_isfun(pf, pnone)
    in
    end
end

(* The rows of height h a room holds in full, with their height p together: one where the room is
   shorter than a row, else within the room. *)
fun tree_page{m:int | m <= PX_SUM_MAX}{h:pos}(
    room: int(m),
    row_h: int(h)
): [r:pos | r <= PX_SUM_MAX] [p:int | p <= max(m,h)] (MUL(r, h, p) | int(r)) =
    if room < row_h then
        (mul_make{1,h}() | 1)
    else let
        prval () = quotient_le{m,h}()
        prval [q:int,rest:int] pdm = divmod_istot{m,h}()
        prval () = divmod_mul_elim(pdm)
        prval pq = divmod_elim(pdm)
        prval () = tree_page_holds(pq)
    in
        (pq | arith_ndiv(room, row_h))
    end

(* The rows the tree area holds in full (at least one). *)
(* The sidebar's end in a window h tall: a narrow window has its bar below. *)
fun side_end(s: &App_record, h: PxSumPos): PxSumNat =
    if is_on(s.narrow) then
        max(0, arith_sub(h, UI_TOUCH_SIZE))
    else
        h

(* The first of the visible rows before v that fill no more than room with those after them. *)
fun tree_first_from{v:nat | v <= TREE_ROWS_MAX} .<v>. (
    s: &App_record,
    v: int(v),
    room: PxSumNat
): [r:nat | r <= v] int(r) =
    if v = 0 then
        0
    else let
        val source = tree_source_for_view(s, arith_sub(v, 1))
        val tall = tree_row_tall(s, source)
    in
        if tall > room then
            v
        else
            tree_first_from(s, arith_sub(v, 1), arith_sub(room, tall))
    end

(* The first visible row of a page that ends with visible row last: last itself where the page is shorter than it. *)
fun tree_first_for{v:nat | v <= TREE_ROWS_MAX}(
    s: &App_record,
    last: int(v),
    h: PxSumPos
): [r:nat | r <= v] int(r) = let
    val room = arith_sub(side_end(s, h), tree_top_y_of(s))
    val source = tree_source_for_view(s, last)
    val rest = arith_sub(room, tree_row_tall(s, source))
in
    tree_first_from(s, last, max(0, rest))
end

(* In a narrow window, where rows differ in height: those of the last page. *)
fun tree_page_rows(s: &App_record, h: PxSumPos): [r:pos | r <= PX_SUM_MAX] int(r) =
    if is_off(s.narrow) then let
        val (_ | rows) = tree_page(arith_sub(side_end(s, h), tree_top_y_of(s)), tree_row_h(s))
    in
        rows
    end else let
        val total = tree_visible_count(s)
    in
        if total = 0 then
            1
        else let
            val last = arith_sub(total, 1)
        in
            arith_sub(total, tree_first_for(s, last, h))
        end
    end

fun tree_overflows(s: &App_record, h: PxSumPos): bool = tree_visible_count(s) > tree_page_rows(s, h)

(* The tree scrolled to the wanted first row, within its range. *)
fun tree_scroll_to(s: &App_record >> _, wanted: Int, h: PxSumPos): void = let
    (* clamp: a tree that fits the page has no scroll range *)
    val limit = max(0, arith_sub(tree_visible_count(s), tree_page_rows(s, h)))
in
    (* clamp: scrolling above the first row stops there *)
    s.treescroll := max(0, min(limit, wanted))
end

(* ---- By pixels ----

   A narrow window scrolls under a finger, and its rows differ in height: there the tree stands where the finger left it,
   within a row too. *)

(* So much of the first row shown is above the tree's top. *)
fun tree_past_px(s: &App_record): natLte(TREE_TALL_MAX) =
    if is_off(s.narrow) then
        0
    else if s.tree_past.view <> s.treescroll then
        0
    else let
        val first = s.treescroll
        val source = tree_source_for_view(s, first)
        val tall = tree_row_tall(s, source)
    in
        min(s.tree_past.px, arith_sub(tall, 1))
    end

(* A place of the tree: px below the top of visible row view. *)
fun tree_place_set(s: &App_record >> _, at: TreePast): void = let
    val () = s.treescroll := at.view
in
    s.tree_past := at
end

(* The place up pixels above the top of visible row v; the tree's top when there is less. *)
fun tree_place_above{v:nat | v <= TREE_ROWS_MAX} .<v>. (
    s: &App_record,
    v: int(v),
    up: PxSumNat
): TreePast =
    if v = 0 then
        @{view = 0, px = 0}
    else let
        val above = arith_sub(v, 1)
        val source = tree_source_for_view(s, above)
        val tall = tree_row_tall(s, source)
    in
        if up <= tall then
            @{view = above, px = arith_sub(tall, up)}
        else
            tree_place_above(s, above, arith_sub(up, tall))
    end

fun tree_room(s: &App_record, h: PxSumPos): PxSumNat =
    max(0, arith_sub(side_end(s, h), tree_top_y_of(s)))

(* No place is further down than the one that has the last row's end at the end of the page. *)
fun tree_clamp_place(s: &App_record >> _, h: PxSumPos): void = let
    val rows = tree_visible_count(s)
    val room = tree_room(s, h)
    val last = tree_place_above(s, rows, room)
    val past = tree_past_px(s)
in
    if s.treescroll > last.view then
        tree_place_set(s, last)
    else if s.treescroll < last.view then
        ()
    else if past > last.px then
        tree_place_set(s, last)
    else
        ()
end

fun tree_clamp_scroll(s: &App_record >> _, h: PxSumPos): void =
    if is_off(s.narrow) then
        tree_scroll_to(s, s.treescroll, h)
    else
        tree_clamp_place(s, h)

(* Brings visible row vi onto the page with up to two rows around it; a row already on the
   page moves nothing. *)
fun tree_show_even(s: &App_record >> _, vi: TreeRows, h: PxSumPos): void = let
    val rows = tree_page_rows(s, h)
    val around = min(2, arith_ndiv(arith_sub(rows, 1), 2))
    val wanted = (
        if vi < s.treescroll then
            arith_sub(vi, around)
        else if vi >= arith_add(s.treescroll, rows) then
            arith_sub(arith_add(vi, arith_add(around, 1)), rows)
        else
            s.treescroll
    ): Int
in
    tree_scroll_to(s, wanted, h)
end

(* The same where rows differ in height. *)
fun tree_show_uneven(s: &App_record >> _, vi: TreeRows, h: PxSumPos): void =
    if vi < s.treescroll then
        tree_scroll_to(s, arith_sub(vi, 2), h)
    else if vi = s.treescroll andalso tree_past_px(s) > 0 then
        tree_scroll_to(s, arith_sub(vi, 2), h)
    else if s.treescroll >= tree_first_for(s, vi, h) then
        tree_scroll_to(s, s.treescroll, h)
    else let
        val after = min(TREE_ROWS_MOST, arith_add(vi, 2))
        (* the row itself stays, however tall those after it are *)
        val first = min(vi, tree_first_for(s, after, h))
    in
        tree_scroll_to(s, first, h)
    end

fun tree_scroll_to_show(s: &App_record >> _, vi: TreeRows, h: PxSumPos): void =
    if is_off(s.narrow) then
        tree_show_even(s, vi, h)
    else
        (* the heights around it are known in the next frame (ensure_tree_lines) *)
        s.tree_show := vi

(* ---- The search results' scroll ---------------------------------------------------

   The same rule over the result rows of the last drawn layout (search_layout). *)
fun search_overflows(s: &App_record): bool =
    s.search_layout.rows > 0 andalso search_visible_count(s.hmeta, s.ixq) > s.search_layout.rows

(* In a narrow window the results go by pixels under a finger, as the tree does (tree_past_px). *)
fun search_past_px(s: &App_record): SearchPx =
    if is_off(s.narrow) then
        0
    else if s.search_past.row <> s.hscroll then
        0
    else
        min(s.search_past.px, arith_sub(s.search_layout.rowHeight, 1))

(* The visible result row under y, ~1 above the results. *)
fun search_view_at(s: &App_record, y: DragPos): [r:int | ~1 <= r] int(r) = let
    val g = s.search_layout
    val top = g.resultsTop
in
    if is_off(s.narrow) then
        search_visible_hit(g, y, s.hscroll)
    else if y < top then
        ~1
    else let
        val depth = arith_add(arith_sub(y, top), search_past_px(s))
        (* clamp: no row is further down than the page; the last one may be cut by its end *)
        val below = min(PX_SUM_MAX_VALUE, quotient(depth, g.rowHeight))
    in
        arith_add(s.hscroll, below)
    end
end

(* ---- The sidebar's resize handle --------------------------------------------------

   It takes the pixels on both sides of the sidebar's edge; beside a scroll bar (the file
   tree's or the search results') only those outside the edge, so that the bar stays the
   list's. *)
fun sidebar_bar_at(s: &App_record, y: Place): bool =
    if is_side_files(s.side) then
        y >= tree_top_y_of(s) andalso tree_overflows(s, s.last_h)
    else if is_side_search(s.side) then
        y >= s.search_layout.resultsTop andalso search_overflows(s)
    else
        false

fun side_grab_hit(s: &App_record, x: Place, y: Place): bool =
    not(is_side_none(s.side))
        andalso is_off(s.narrow)
        andalso y >= s.tb_h
        andalso x >= arith_sub(s.sidew, arith_ndiv(UI_SIDEBAR_GRAB_WIDTH, 2))
        andalso x < arith_add(s.sidew, arith_ndiv(UI_SIDEBAR_GRAB_WIDTH, 2))
        andalso (x >= s.sidew orelse not(sidebar_bar_at(s, y)))

fun side_divider_hovered(s: &App_record): bool = side_grab_hit(s, s.hoverx, s.hovery)

(* The row under y and the top of its place on screen; above the tree no row, and the tree's top. *)
typedef TreeHit = @{
    source = TreeSource,
    top = [t:nat | t <= SEARCH_PX_MAX] int(t)
}

(* The visible row view, whose top is at top, and the left - 1 rows after it: the one y lies in. *)
fun tree_hit_from
    {n,v:nat | n + v <= 2 * TREE_ROWS_MAX}
    {y:nat | y <= SEARCH_PX_MAX}
    {t:int | ~TREE_TALL_MAX <= t; t <= y}
    .<n>.
(s: &App_record, left: int(n), view: int(v), top: int(t), y: int(y)): TreeHit =
    if left = 0 then
        @{source = ~1, top = max(0, top)}
    else let
        val source = tree_source_for_view(s, view)
        val below = arith_add(top, tree_row_tall(s, source))
    in
        if y < below then
            @{source = source, top = max(0, top)}
        else
            tree_hit_from(s, arith_sub(left, 1), arith_add(view, 1), below, y)
    end

fun tree_hit_at_y(s: &App_record, y: DragPos): TreeHit = let
    val top_y = tree_top_y_of(s)
in
    if y < top_y then
        @{source = ~1, top = top_y}
    else if is_on(s.narrow) then let
        val rows = tree_visible_count(s)
        val first = s.treescroll
        val top = arith_sub(top_y, tree_past_px(s))
    in
        tree_hit_from(s, rows, first, top, y)
    end else let
        val row_h = tree_row_h(s)
        val depth = arith_sub(y, top_y)
    in
        @{
            source = tree_source_for_view(s, arith_add(s.treescroll, quotient(depth, row_h))),
            top = arith_add(top_y, step_start(depth, row_h))
        }
    end
end

fun tree_source_at_y(s: &App_record, y: DragPos): TreeSource = (tree_hit_at_y(s, y)).source

fun tree_toggle_source(pf: !Ingress | s: &App_record >> _, source: TreeSource): void =
    if source >= 0 andalso is_dir_mark(meta_dir(s.tmeta, source), DirYes) then let
        val current = tree_row_open_state(s, source)
        val next =
            case+ current of
            | Off() => On
            | On() => Off
        val () = s.drag := DragNone
        val () = s.dragi := ~1
        val () = tree_open_put(s, source, next)
        val () = sync_open_dirs_from_tree(s)
    in
        save_app_session(pf | s)
    end else
        ()
