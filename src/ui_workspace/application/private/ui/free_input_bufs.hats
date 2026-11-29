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

fun free_index_bufs(ixf: IxFiles, ixs: Buf, ixp: Buf, ixb: Buf, ixq: Buf, hjump: Buf): void = let
    val () = ix_files_free(ixf)
    val () = buf_free(ixs)
    val () = buf_free(ixp)
    val () = buf_free(ixb)
    val () = buf_free(ixq)
    val () = buf_free(hjump)
in
end

fun free_font_bufs(fpaths: Buf, fnames: Buf, fmeta: Buf, font_path: Buf): void = let
    val () = buf_free(fpaths)
    val () = buf_free(fnames)
    val () = buf_free(fmeta)
    val () = buf_free(font_path)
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
    val () = closed_docs_free(closed)
    val () = tabs_free(ts2)
    val () = cache_free(cache)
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
                val () = sync_tab_pane(s.tab_pane, tabs_len(s.tabs), s.split, s.righti)
            in
                fold@(app_val)
            end
    val+ ~APP(s) = app_val
    val () = literal_pattern_release(s.search_pattern)
    val () = app_save_everything(pf | s.tabs, s.vault)
    val ts2 = app_tabs_flush_paths(pf | s.tabs, s.vault)
    val side_open = (if is_side_none(s.side) then 0 else 1)
    val () = save_session_impl(
        pf | s.vault,
        s.font_path,
        s.fontpx,
        s.doc_fontpx,
        s.viewmode,
        s.split,
        s.active,
        s.righti,
        side_open,
        s.sidew,
        s.tab_pane,
        s.open_dirs,
        ts2
    )
    val () = free_input_bufs(s.clip, s.promptb, s.query, s.tree, s.tmeta, s.topen)
    val () = free_search_bufs(s.hits, s.hmeta, s.scratch, s.imgpath)
    val () = free_index_bufs(s.ixf, s.ixs, s.ixp, s.ixb, s.ixq, s.hjump)
    val () = free_font_bufs(s.fpaths, s.fnames, s.fmeta, s.font_path)
    val () = tab_hist_free(s.tab_hists)
    val () = keymap_free(s.keymap)
    val () = buf_free(s.notice)
    val () = ingress_watch_close(s.watch)
    val () = ingress_watch_close(s.copies)
    val () = merge_slot_free(s.merge)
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

fun pane_of(sfocus: Toggle, active: int, righti: int): int =
    if is_off(sfocus) then active else righti

fun tree_open_code(state: Toggle): int =
    case+ state of
    | Off() => 0
    | On() => 1

fun tree_open_of_code(code: int): Toggle = if ieq(code, tree_open_code(On)) then On else Off

fun skip_to_lf(b: !Buf, i: int, n: int): int = let
    val r = buf_find_byte(b, airlock_int(i), airlock_int(n), CHAR_LF)
in
    if ige(r, 0) then r else n
end

(* left = bytes of lines[cur, n) still unvisited; every step moves cur past a newline, and the
   step is taken only when the remaining span shrinks. *)
fun is_in_lines_run{k:nat} .<k>. (left: int(k), lines: !Buf, p: !Buf, cur: int, n: int): bool =
    if left = 0 then
        false
    else let
        val e = skip_to_lf(lines, cur, n)
        val len = isub(e, cur)
        val plen = buf_len(p)
        val matches = ieq(len, plen) andalso buf_range_eq(lines, cur, p, 0, len)
        val [next_left:int] next_left = airlock_int(isub(n, iadd(e, 1)))
    in
        if matches then
            true
        else if next_left < 0 then
            false
        else if next_left < left then
            is_in_lines_run(next_left, lines, p, iadd(e, 1), n)
        else
            false
    end

fun is_in_lines(lines: !Buf, p: !Buf): bool = let
    val [m:int] m = airlock_int(buf_len(lines))
in
    if m >= 0 then
        is_in_lines_run(m, lines, p, 0, m)
    else let
        val () = println!("event=is_in_lines status=rejected reason=negative_length")
    in
        false
    end
end

fun check_row_open(tree: !Buf, meta: &Buf >> _, open_dirs: !Buf, i: int): int =
    if is_dir_mark(meta_dir(meta, i), DirYes) andalso igt(buf_len(open_dirs), 0) then let
        var tmp = buf_make(CHECK_ROW_OPEN_TMP_INITIAL_BYTES)
        val () = row_path(tree, meta, i, tmp)
        val is_open = is_in_lines(open_dirs, tmp)
        val () = buf_free(tmp)
    in
        if is_open then 1 else 0
    end else
        0

fun tree_open_defaults_m{rem:nat} .<rem>. (
    tree: !Buf,
    meta: &Buf >> _,
    open_dirs: !Buf,
    open_rows: &Buf >> Buf,
    i: int,
    rem: int(rem)
): void =
    if rem > 0 then let
        val code = check_row_open(tree, meta, open_dirs, i)
    in
        buffer_push_byte(open_rows, code);
        tree_open_defaults_m(tree, meta, open_dirs, open_rows, iadd(i, 1), rem - 1)
    end else
        buffer_preserve(open_rows)

fun tree_open_defaults(
    tree: !Buf,
    meta: &Buf >> _,
    open_dirs: !Buf,
    open_rows: &Buf >> Buf,
    n: int
): void = let
    val [k:int] k = airlock_int(n)
in
    if k > 0 then
        tree_open_defaults_m(tree, meta, open_dirs, open_rows, 0, k)
    else
        buffer_preserve(open_rows)
end

(* Open state of tree row `row`: one code byte per row; a row beyond the table is
   closed (explicit), the read is proven by bufn_len <= capacity. *)
fun tree_open_at_in{c:nat}(b: !BufN(c), row: int): Toggle = let
    val [l:int] l = bufn_len(b)
    val [k:int] k = airlock_int(row)
in
    if k >= 0 then (
        if k < l then
            tree_open_of_code(bufn_get(b, k))
        else
            Off
    ) else
        Off
end

fun tree_row_open_state(s: &App_record, row: int): Toggle = let
    val () = buf_index_var(s.topen)
    val v = tree_open_at_in(s.topen, row)
    val () = buf_unindex_var(s.topen)
in
    v
end

fun tree_open_put_in{c:nat}(b: !BufN(c), row: int, code: int): void = let
    val [l:int] l = bufn_len(b)
    val [k:int] k = airlock_int(row)
in
    if k >= 0 then
        (if k < l then bufn_set(b, k, code) else ())
    else
        ()
end

fun tree_open_put(s: &App_record >> _, row: int, code: int): void = let
    val () = buf_index_var(s.topen)
    val () = tree_open_put_in(s.topen, row, code)
in
    buf_unindex_var(s.topen)
end

fun tree_row_is_open(s: &App_record, row: int): bool =
    is_dir_mark(meta_dir(s.tmeta, row), DirYes) andalso is_on(tree_row_open_state(s, row))

fun tree_row_hidden(depth: int, hidden_depth: int): bool =
    ige(hidden_depth, 0) andalso igt(depth, hidden_depth)

fun tree_next_hidden(s: &App_record, row: int, depth: int, hidden_depth: int): int =
    if tree_row_is_open(s, row) then
        hidden_depth
    else if is_dir_mark(meta_dir(s.tmeta, row), DirYes) then
        depth
    else
        hidden_depth

fun tree_source_m{rem:nat} .<rem>. (
    s: &App_record,
    source: int,
    wanted: int,
    visible: int,
    hidden_depth: int,
    rem: int(rem)
): int =
    if rem <= 0 then
        ~1
    else (
        case+ meta_depth(s.tmeta, source) of
        | ~Some_vt(depth) => let
                val hidden = tree_row_hidden(depth, hidden_depth)
                val active_hidden = if not(hidden) then ~1 else hidden_depth
                val next_hidden = tree_next_hidden(s, source, depth, active_hidden)
            in
                if hidden then
                    tree_source_m(s, iadd(source, 1), wanted, visible, active_hidden, rem - 1)
                else if ieq(visible, wanted) then
                    source
                else
                    tree_source_m(
                        s,
                        iadd(source, 1),
                        wanted,
                        iadd(visible, 1),
                        next_hidden,
                        rem - 1
                    )
            end
        (* The table ends before the row count says: no further visible row. *)
        | ~None_vt() => ~1
    )

fun tree_source_for_view(s: &App_record, wanted: int): int = let
    val [k:int] k = airlock_int(s.tn)
in
    if ilt(wanted, 0) then
        ~1
    else if k <= 0 then
        ~1
    else
        tree_source_m(s, 0, wanted, 0, ~1, k)
end

fun tree_count_visible{rem:nat} .<rem>. (
    s: &App_record,
    source: int,
    visible: int,
    hidden_depth: int,
    rem: int(rem)
): int =
    if rem <= 0 then
        visible
    else (
        case+ meta_depth(s.tmeta, source) of
        | ~Some_vt(depth) => let
                val hidden = tree_row_hidden(depth, hidden_depth)
                val active_hidden = if not(hidden) then ~1 else hidden_depth
                val next_visible = if hidden then visible else iadd(visible, 1)
                val next_hidden =
                    if hidden then
                        active_hidden
                    else
                        tree_next_hidden(s, source, depth, active_hidden)
            in
                tree_count_visible(s, iadd(source, 1), next_visible, next_hidden, rem - 1)
            end
        | ~None_vt() => visible
    )

fun tree_visible_count(s: &App_record): int = let
    val [k:int] k = airlock_int(s.tn)
in
    if k >= 0 then
        tree_count_visible(s, 0, 0, ~1, k)
    else let
        val () = println!("event=tree_visible_count status=rejected reason=negative_row_count")
    in
        0
    end
end

(* ---- The tree's scroll -----------------------------------------------------------

   One rule: only what overflows the page scrolls (h is the window height). The scroll is
   bounded wherever the tree is drawn or moved, so a closed folder, a taller window or a
   new list never leaves rows above the page; it moves otherwise only when the user scrolls
   or a row has to be brought into view. *)

(* The rows the tree area holds in full (at least one). *)
fun tree_page_rows(s: &App_record, h: int): int =
    imax(1, idiv(isub(h, tree_top_y_of(s)), tree_row_h(s)))

fun tree_overflows(s: &App_record, h: int): bool = igt(tree_visible_count(s), tree_page_rows(s, h))

fun tree_clamp_scroll(s: &App_record >> _, h: int): void = let
    (* clamp: a tree that fits the page has no scroll range *)
    val limit = imax(0, isub(tree_visible_count(s), tree_page_rows(s, h)))
in
    (* clamp: scrolling above the first row stops there *)
    s.treescroll := imax(0, imin(limit, s.treescroll))
end

(* Brings visible row vi onto the page with up to two rows around it; a row already on the
   page moves nothing. *)
fun tree_scroll_to_show(s: &App_record >> _, vi: int, h: int): void = let
    val rows = tree_page_rows(s, h)
    val around = imin(2, idiv(isub(rows, 1), 2))
    val () =
        if ilt(vi, s.treescroll) then
            s.treescroll := isub(vi, around)
        else if ige(vi, iadd(s.treescroll, rows)) then
            s.treescroll := isub(iadd(vi, iadd(around, 1)), rows)
        else
            ()
in
    tree_clamp_scroll(s, h)
end

(* ---- The search results' scroll ---------------------------------------------------

   The same rule over the result rows of the last drawn layout (search_layout). *)
fun search_overflows(s: &App_record): bool =
    igt(s.search_layout.rows, 0)
        andalso igt(search_visible_count(s.hmeta, s.ixq), s.search_layout.rows)

(* ---- The sidebar's resize handle --------------------------------------------------

   It takes the pixels on both sides of the sidebar's edge; beside a scroll bar (the file
   tree's or the search results') only those outside the edge, so that the bar stays the
   list's. *)
fun sidebar_bar_at(s: &App_record, y: int): bool =
    if is_side_files(s.side) then
        ige(y, tree_top_y_of(s)) andalso tree_overflows(s, s.last_h)
    else if is_side_search(s.side) then
        ige(y, s.search_layout.resultsTop) andalso search_overflows(s)
    else
        false

fun side_grab_hit(s: &App_record, x: int, y: int): bool =
    not(is_side_none(s.side))
        andalso ige(y, s.tb_h)
        andalso ige(x, isub(s.sidew, idiv(UI_SIDEBAR_GRAB_WIDTH, 2)))
        andalso ilt(x, iadd(s.sidew, idiv(UI_SIDEBAR_GRAB_WIDTH, 2)))
        andalso (ige(x, s.sidew) orelse not(sidebar_bar_at(s, y)))

fun side_divider_hovered(s: &App_record): bool = side_grab_hit(s, s.hoverx, s.hovery)

fun tree_source_at_y(s: &App_record, y: int): int = let
    val top_y = tree_top_y_of(s)
in
    if ilt(y, top_y) then
        ~1
    else let
        val row_h = tree_row_h(s)
    in
        tree_source_for_view(s, iadd(s.treescroll, idiv(isub(y, top_y), row_h)))
    end
end

fun tree_toggle_source(pf: !Ingress | s: &App_record >> _, source: int): void =
    if ige(source, 0) andalso is_dir_mark(meta_dir(s.tmeta, source), DirYes) then let
        val current = tree_row_open_state(s, source)
        val next =
            case+ current of
            | Off() => On
            | On() => Off
        val () = s.drag := DragNone
        val () = s.dragi := ~1
        val () = tree_open_put(s, source, tree_open_code(next))
        val () = sync_open_dirs_from_tree(s)
    in
        save_app_session(pf | s)
    end else
        ()
