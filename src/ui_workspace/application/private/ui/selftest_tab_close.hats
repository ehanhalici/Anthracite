(* A closed tab takes its pane and its history with it (tab_close_at): the other tabs stay in their
   panes, a pane left without tabs ends the split before the next frame is laid out, and a tab whose
   note could not be saved keeps both. The same holds for the tabs of what the tree deletes
   (exec_tree_delete). The vault is that of selftest_open_in_place. *)
fun close_note_opened(pf: !Ingress | s: &App_record >> _, name: string, pane: PaneIx): void = let
    val () = leave_file(pf | s.vault, name, "not\n")
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts = app_tabs_open(pf | ts0, need_path_in(buf_cstr(s.vault), name))
    val at = arith_sub(tabs_len(ts), 1)
    val () = sync_tab_pane(s.tab_pane, tabs_len(ts))
    val () = tab_pane_put(s.tab_pane, at, pane)
    val ph = s.tabs
    val () = s.tabs := ts
in
    pending_work_publish(tabs_free(ph))
end

fun close_at(pf: !Ingress | s: &App_record >> _, ti: TabIx): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts = tab_close_at(pf | s, ts0, ti)
    val ph = s.tabs
    val () = s.tabs := ts
in
    pending_work_publish(tabs_free(ph))
end

(* A split with a.md and c.md on the left, b.md and d.md on the right, in that order of tabs:
   a b c d. The right pane shows d.md and has the focus; a.md has unwritten edits. *)
fun close_state(pf: !Ingress | root: string): App_record = let
    var s: App_record = leave_state(pf | root, LeaveByTree())
    val () = sync_tab_pane(s.tab_pane, 1)
    val () = tab_pane_put(s.tab_pane, 0, 0)
    val () = close_note_opened(pf | s, "b.md", 1)
    val () = close_note_opened(pf | s, "c.md", 0)
    val () = close_note_opened(pf | s, "d.md", 1)
    val () = s.split := On
    val () = s.focus := On
    val () = s.active := 2
    val () = s.righti := 3
in
    s
end

(* b.md goes: c.md and d.md are one place further left, each still shown in its pane. *)
fun close_keeps_panes(pf: !Ingress | s: &App_record >> _): bool = let
    val () = close_at(pf | s, 1)
    val left = tab_pane_at(s.tab_pane, 0) = 0 andalso tab_pane_at(s.tab_pane, 1) = 0
    val right = tab_pane_at(s.tab_pane, 2) = 1
    val shown = s.active = 1 andalso s.righti = 2
    val names = leave_tab_is(s, 1, "c.md") andalso leave_tab_is(s, 2, "d.md")
in
    tabs_len(s.tabs) = 3
        andalso left
        andalso right
        andalso shown
        andalso names
        andalso is_on(s.split)
end

(* The last tab of the right pane goes: the pane on the left has the whole width at once. *)
fun close_ends_split(pf: !Ingress | s: &App_record >> _): bool = let
    val () = close_at(pf | s, 2)
    val whole = pane_half(s.split, 1000) = 1000
in
    whole andalso is_off(s.focus) andalso s.active = 1 andalso tabs_len(s.tabs) = 2
end

(* The last of the tabs goes while it is shown: the one before it is shown. *)
fun close_shows_neighbour(pf: !Ingress | s: &App_record >> _): bool = let
    val () = close_note_opened(pf | s, "f.md", 0)
    val () = s.active := 2
    val () = close_at(pf | s, 2)
in
    tabs_len(s.tabs) = 2 andalso s.active = 1 andalso leave_tab_is(s, 1, "c.md")
end

(* a.md was written by another program: its tab stays, and so does what is known of both tabs. *)
fun close_refused_keeps(pf: !Ingress | s: &App_record >> _): bool = let
    val () = leave_file(pf | s.vault, "a.md", "disari\n")
    val () = close_note_opened(pf | s, "e.md", 1)
    val () = s.split := On
    val () = s.righti := 2
    val () = close_at(pf | s, 0)
    val panes = tab_pane_at(s.tab_pane, 0) = 0 andalso tab_pane_at(s.tab_pane, 2) = 1
in
    tabs_len(s.tabs) = 3 andalso panes andalso is_on(s.split) andalso leave_tab_is(s, 0, "a.md")
end

(* The tree row of the file or directory name, ~1 when the tree has none. *)
fun delete_row_from{n,i:nat | i <= n; n <= TREE_ROWS_MAX} .<n-i>. (
    s: &App_record >> _,
    want: !Buf,
    n: int(n),
    i: int(i)
): TreeSource =
    if i >= n then
        ~1
    else let
        var path = buf_make(256)
        val () = tree_path_of(s.tree, s.tmeta, i, path)
        val same = cstr_same(buffer_c_string(path), buffer_c_string(want))
        val () = buf_free(path)
    in
        if same then
            i
        else
            delete_row_from(s, want, n, i + 1)
    end

(* The menu of the tree is open on name. *)
fun delete_menu_on(pf: !Ingress | s: &App_record >> _, name: string): void = let
    val () = s.side := SideFiles
    val () = s.treedirty := On
    val () = ensure_tree_fresh(pf | s)
    val want = need_path_in(buf_cstr(s.vault), name)
    val () = s.menu_tree_idx := delete_row_from(s, want, s.tn, 0)
in
    buf_free(want)
end

(* The menu's Delete. *)
fun delete_chosen(pf: !Ingress | s: &App_record >> _): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts = exec_tree_delete(pf | s, ts0)
    val ph = s.tabs
    val () = s.tabs := ts
in
    pending_work_publish(tabs_free(ph))
end

fun delete_named(pf: !Ingress | s: &App_record >> _, name: string): void = let
    val () = delete_menu_on(pf | s, name)
in
    delete_chosen(pf | s)
end

(* The tab at idx was at a.md before: it has a way back, and no other tab has one. *)
fun delete_way_back(s: &App_record >> _, idx: TabIx): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val () = app_sync_tab_hists(s, ts)
    val ph = s.tabs
    val () = s.tabs := ts
    val () = pending_work_publish(tabs_free(ph))
    val a = need_path_in(buf_cstr(s.vault), "a.md")
    val d = need_path_in(buf_cstr(s.vault), "d.md")
    val hl = app_take_tab_hists(s)
    val () = app_put_tab_hists(s, tab_hist_push(hl, idx, a, 0LL, 0, d, 0LL, 0))
    val () = buf_free(a)
in
    buf_free(d)
end

(* What is left of a b c d without b: c.md and d.md in their panes, shown, d.md with its way back. *)
fun delete_left_whole(s: &App_record >> _): bool = let
    val panes =
        tab_pane_at(s.tab_pane, 0) = 0
            andalso tab_pane_at(s.tab_pane, 1) = 0
            andalso tab_pane_at(s.tab_pane, 2) = 1
    val names = leave_tab_is(s, 1, "c.md") andalso leave_tab_is(s, 2, "d.md")
    val back = tab_hist_can_back(s.tab_hists, 2) andalso not(tab_hist_can_back(s.tab_hists, 1))
in
    tabs_len(s.tabs) = 3
        andalso panes
        andalso names
        andalso back
        andalso is_on(s.split)
        andalso s.active = 1
        andalso s.righti = 2
end

fun delete_note(pf: !Ingress | root: string): bool = let
    var s: App_record = close_state(pf | root)
    val () = delete_way_back(s, 3)
    val () = delete_named(pf | s, "b.md")
    val whole = delete_left_whole(s)
    val () = selftest_search_release(s)
in
    whole
end

(* The tabs a, klasor/x, klasor/y, c, d: the directory goes with both of its tabs. *)
fun delete_directory(pf: !Ingress | root: string): bool = let
    var s: App_record = leave_state(pf | root, LeaveByTree())
    val () = sync_tab_pane(s.tab_pane, 1)
    val () = tab_pane_put(s.tab_pane, 0, 0)
    val dir = need_path_in(buf_cstr(s.vault), "klasor")
    val () = ensure_dir_report(pf | buf_cstr(dir))
    val () = buf_free(dir)
    val () = close_note_opened(pf | s, "klasor/x.md", 0)
    val () = close_note_opened(pf | s, "klasor/y.md", 1)
    val () = close_note_opened(pf | s, "c.md", 0)
    val () = close_note_opened(pf | s, "d.md", 1)
    val () = s.split := On
    val () = s.focus := On
    val () = s.active := 3
    val () = s.righti := 4
    val () = delete_way_back(s, 4)
    val () = delete_named(pf | s, "klasor")
    val whole = delete_left_whole(s)
    val () = selftest_search_release(s)
in
    whole
end

(* The only tab goes: an empty one is shown. *)
fun delete_only_tab(pf: !Ingress | root: string): bool = let
    var s: App_record = leave_state(pf | root, LeaveByTree())
    val () = delete_way_back(s, 0)
    val () = delete_named(pf | s, "a.md")
    val alone = tabs_len(s.tabs) = 1 andalso s.active = 0 andalso not(leave_tab_is(s, 0, "a.md"))
    val back = tab_hist_can_back(s.tab_hists, 0)
    val () = selftest_search_release(s)
in
    alone andalso not(back)
end

(* What could not be deleted keeps its tab, in its pane: the vault is another one by now, so the row
   lies outside it and its note is not touched. *)
fun delete_failed_keeps(pf: !Ingress | root: string): bool = let
    var s: App_record = close_state(pf | root)
    val () = delete_menu_on(pf | s, "b.md")
    val vault = s.vault
    val () = s.vault := need_path_in(root, "baska-kasa")
    val () = delete_chosen(pf | s)
    val other = s.vault
    val () = s.vault := vault
    val () = buf_free(other)
    val stays = tabs_len(s.tabs) = 4 andalso leave_tab_is(s, 1, "b.md")
    val pane = tab_pane_at(s.tab_pane, 1) = 1
    val inside = leave_file_is(pf | s.vault, "b.md", "not\n")
    val () = selftest_search_release(s)
in
    stays andalso pane andalso inside
end

fun selftest_tab_delete(pf: !Ingress | root: string): natLte(1) = let
    val note = delete_note(pf | root)
    val directory = delete_directory(pf | root)
    val only = delete_only_tab(pf | root)
    val failed = delete_failed_keeps(pf | root)
    val () = println!(
        "event=tab_delete note=",
        note,
        " directory=",
        directory,
        " only=",
        only,
        " failed=",
        failed
    )
in
    if note andalso directory andalso only andalso failed then
        1
    else
        0
end

fun selftest_tab_close(pf: !Ingress | root: string): natLte(1) = let
    var s: App_record = close_state(pf | root)
    val panes = close_keeps_panes(pf | s)
    val split = close_ends_split(pf | s)
    val neighbour = close_shows_neighbour(pf | s)
    val refused = close_refused_keeps(pf | s)
    val () = selftest_search_release(s)
    val () = println!(
        "event=tab_close panes=",
        panes,
        " split=",
        split,
        " neighbour=",
        neighbour,
        " refused=",
        refused
    )
in
    if panes andalso split andalso neighbour andalso refused then
        1
    else
        0
end
