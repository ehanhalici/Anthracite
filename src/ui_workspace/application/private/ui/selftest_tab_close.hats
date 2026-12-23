(* A closed tab takes its pane and its history with it (tab_close_at): the other tabs stay in their
   panes, a pane left without tabs ends the split before the next frame is laid out, and a tab whose
   note could not be saved keeps both. The vault is that of selftest_open_in_place. *)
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
    tabs_free(ph)
end

fun close_at(pf: !Ingress | s: &App_record >> _, ti: TabIx): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts = tab_close_at(pf | s, ts0, ti)
    val ph = s.tabs
    val () = s.tabs := ts
in
    tabs_free(ph)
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
