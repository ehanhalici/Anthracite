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
    val () = switch_to_vault(pf | s, second)
    val unselected = s.sel = ~1
    val closed = not(selftest_switch_open(pf | s))
    val () = switch_to_vault(pf | s, first)
    val () = save_app_session(pf | s)
    val reopened = selftest_switch_open(pf | s)
    val () = println!(
        "event=vault_switch_tree unselected=",
        unselected,
        " closed=",
        closed,
        " reopened=",
        reopened
    )
in
    unselected andalso closed andalso reopened
end

fun selftest_vault_switch(pf: !Ingress | root: string): natLte(1) = let
    val first = selftest_switch_vault(pf | root, "switch-first", "acik")
    val second = selftest_switch_vault(pf | root, "switch-second", "kapali")
    (* listed, so its session has a directory of its own *)
    val () = config_set_active_vault(pf | buffer_c_string(first))
    var s: App_record = selftest_app_make(pf | buffer_clone(first), make_empty_tabs(), ViewEdit())
    (* a switch watches the new vault *)
    val idle = s.watch
    val () = s.watch := ingress_watch_open(pf | )
    val () = ingress_watch_close(idle)
    val ok = selftest_switch_steps(pf | s, buffer_c_string(first), buffer_c_string(second))
    val () = selftest_search_release(s)
    val () = buf_free(first)
    val () = buf_free(second)
in
    if ok then 1 else 0
end
