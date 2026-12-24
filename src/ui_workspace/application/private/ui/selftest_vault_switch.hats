(* The file tree over a vault switch: the folders left open in a vault are those of its own
   session, never of the rows of the vault left behind, and no row stays selected. Each vault
   has one folder (its first row) and one note. *)
fun selftest_switch_vault(pf: !Ingress | root: string, name: string, folder: string): Buf = let
    val vault = need_path_in(root, name)
    val () = selftest_scroll_dir(pf | root, name)
    val () = selftest_scroll_dir(pf | buffer_c_string(vault), folder)
    val () = selftest_scroll_note(pf | buffer_c_string(vault), "not.md")
in
    vault
end

(* The tree listed: whether its first row is an open folder. *)
fun selftest_switch_open(pf: !Ingress | s: &App_record >> _): bool = let
    val () = ensure_tree_fresh(pf | s)
in
    s.tn > 0 andalso tree_row_is_open(s, 0)
end

(* Beside the note of a vault: the text a save that was cut off left there. *)
fun selftest_switch_left(pf: !Ingress | vault: string): void = let
    val note = need_path_in(vault, "not.md")
    val place = path_beside(buffer_c_string(note), BesideStaged(), 0)
    var body = selftest_bound_text("yarım kalan kayıt\n")
    (* why: a file that was not written fails the check that reads its note *)
    val _ = app_write_text(pf | place, body)
    val () = buf_free(body)
    val () = buf_free(place)
in
    buf_free(note)
end

(* The switch made a note of it, and the notice line says so. *)
fun selftest_switch_recovered(pf: !Ingress | s: &App_record >> _, second: string): bool = let
    val note = need_path_in(second, "not (kurtarılan).md")
    val made = ingress_exists(pf | buffer_c_string(note))
    val () = buf_free(note)
in
    made andalso buf_len(s.notice) > 0
end

(* first (its folder opened and selected), second (new, so closed), and first again: its session
   is written before the tree is listed, as leaving the application then would write it. *)
fun selftest_switch_steps(
    pf: !Ingress | s: &App_record >> _,
    first: string,
    second: string
): bool = let
    val () = ensure_tree_fresh(pf | s)
    val () = tree_toggle_source(pf | s, 0)
    val () = tree_select(s, 0)
    val () = selftest_switch_left(pf | second)
    val () = switch_to_vault(pf | s, second)
    val recovered = selftest_switch_recovered(pf | s, second)
    val unselected = s.sel = ~1
    val closed = not(selftest_switch_open(pf | s))
    val () = switch_to_vault(pf | s, first)
    val () = session_flush(pf | s)
    val reopened = selftest_switch_open(pf | s)
    val () = println!(
        "event=vault_switch_tree unselected=",
        unselected,
        " closed=",
        closed,
        " reopened=",
        reopened
    )
    val () = println!("event=vault_switch_recovery recovered=", recovered)
in
    unselected andalso closed andalso reopened andalso recovered
end

(* A real watcher instead of the idle one: a switch watches the new vault. *)
fun selftest_watcher_open(pf: !Ingress | s: &App_record >> _): void = let
    val idle = s.watch
    val () = s.watch := ingress_watch_open(pf | )
in
    ingress_watch_close(idle)
end

fun selftest_vault_switch(pf: !Ingress | root: string): natLte(1) = let
    val first = selftest_switch_vault(pf | root, "switch-first", "acik")
    val second = selftest_switch_vault(pf | root, "switch-second", "kapali")
    (* listed, so its session has a directory of its own *)
    val () = config_set_active_vault(pf | buffer_c_string(first))
    var s: App_record = selftest_app_make(pf | buffer_clone(first), make_empty_tabs(), ViewEdit())
    val () = selftest_watcher_open(pf | s)
    val ok = selftest_switch_steps(pf | s, buffer_c_string(first), buffer_c_string(second))
    val () = selftest_search_release(s)
    val () = buf_free(first)
    val () = buf_free(second)
in
    if ok then 1 else 0
end

(* The tab the session says was shown, ~1 without one. *)
fun session_shown(s: !Session): Int =
    case+ s of
    | SessionOf(_, _, _, _, _, _, act, _, _, _) =>
        case+ act of
        | Some_vt(i) => i
        | None_vt() => ~1

fun app_tab_cycled(pf: !Ingress | s: &App_record >> _): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val () = tab_cycle_next(pf | s, ts)
    val ph = s.tabs
    val () = s.tabs := ts
in
    pending_work_publish(tabs_free(ph))
end

(* A frame now: the files of the session it wrote. *)
fun selftest_session_frame(pf: !Ingress | s: &App_record >> _): Nat = let
    val () = performance_reset()
    val () = s.now := ingress_now(pf | )
    val () = session_write_due(pf | s)
    val writes = performance_value(PERF_FILE_WRITES)
in
    if writes = 0ULL then
        0
    else if writes = 1ULL then
        1
    else
        2
end

(* The same when the wait of a pending session is over. *)
fun selftest_session_late(pf: !Ingress | s: &App_record >> _): Nat = let
    val () =
        if s.session_due > 0LL then
            s.session_due := 1LL
        else
            ()
in
    selftest_session_frame(pf | s)
end

(* Many changes of the tab shown make one write, SESSION_WAIT_NS after the first of them; a session
   that is as it was is not written, and a pending one goes with the vault that is left. *)
fun selftest_session_wait(pf: !Ingress | root: string): natLte(1) = let
    val vault = selftest_switch_vault(pf | root, "session-wait", "klasor")
    val other = selftest_switch_vault(pf | root, "session-other", "klasor")
    val () = config_set_active_vault(pf | buffer_c_string(vault))
    val ts = app_tabs_put(tabs_add(make_empty_tabs(), doc_open(), buf_make(0), buf_make(0)))
    var s: App_record = selftest_app_make(pf | buffer_clone(vault), ts, ViewEdit())
    val () = selftest_watcher_open(pf | s)
    val () = session_flush(pf | s)
    val () = performance_enable(1)
    val () = performance_reset()
    val () = app_tab_cycled(pf | s)
    val () = app_tab_cycled(pf | s)
    val () = app_tab_cycled(pf | s)
    val switched = performance_value(PERF_FILE_WRITES)
    val due = s.session_due
    val waits = due > ingress_now(pf | )
    val early = selftest_session_frame(pf | s)
    val late = selftest_session_late(pf | s)
    val again = selftest_session_late(pf | s)
    (* there and back: the same session as the one written *)
    val () = app_tab_cycled(pf | s)
    val () = app_tab_cycled(pf | s)
    val same = selftest_session_late(pf | s)
    val () = performance_enable(0)
    val () = app_tab_cycled(pf | s)
    val shown = s.active
    val () = switch_to_vault(pf | s, buffer_c_string(other))
    val left = config_load_session(pf | buffer_c_string(vault))
    val kept = session_shown(left) = shown andalso s.session_due = 0LL
    val () = session_free(left)
    val () = selftest_search_release(s)
    val () = buf_free(vault)
    val () = buf_free(other)
    val () = println!(
        "event=session_wait switched=",
        switched,
        " early=",
        early,
        " late=",
        late,
        " again=",
        again,
        " same=",
        same,
        " kept=",
        kept
    )
    val once = switched = 0ULL andalso early = 0 andalso late = 1
in
    if waits andalso once andalso again = 0 andalso same = 0 andalso kept then
        1
    else
        0
end
