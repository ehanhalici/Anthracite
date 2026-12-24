(* Another note opened in the tab of a note with unwritten edits (BUG-062): the edits reach the
   note first, and a note that cannot be written, or one that cannot be opened, leaves the tab, its
   text and its history as they were. The three ways into it: a row of the file tree, a link and
   the tab's history. *)
datatype LeaveWay =
    | LeaveByTree
    | LeaveByLink
    | LeaveByBack

fun leave_way_name(way: LeaveWay): string =
    case+ way of
    | LeaveByTree() => "tree"
    | LeaveByLink() => "link"
    | LeaveByBack() => "back"

fun leave_file(pf: !Ingress | vault: !Buf, name: string, text: string): void = let
    val path = need_path_in(buf_cstr(vault), name)
    var body = selftest_bound_text(text)
    (* why: a file that was not written fails the check that reads it *)
    val _ = app_write_text(pf | path, body)
    val () = buf_free(body)
in
    buf_free(path)
end

(* The note holds bytes that are no UTF-8. *)
fun leave_file_spoilt(pf: !Ingress | vault: !Buf, name: string): void = let
    val path = need_path_in(buf_cstr(vault), name)
    var body = buf_make(4)
    val () = buf_push(body, 97)
    val () = buf_push(body, 255)
    (* why: a file that was not written opens, and the check of the tab fails *)
    val _ = app_write_text(pf | path, body)
    val () = buf_free(body)
in
    buf_free(path)
end

fun leave_file_is(pf: !Ingress | vault: !Buf, name: string, text: string): bool = let
    val path = need_path_in(buf_cstr(vault), name)
    val r = ingress_read_file(pf | buf_cstr(path), 4096)
    val () = buf_free(path)
in
    case+ r of
    | ~FileBytes(b) => let
            val expected = selftest_bound_text(text)
            val same = buffer_equal_from(b, expected, 0)
            val () = buf_free(b)
            val () = buf_free(expected)
        in
            same
        end
    | ~FileMissing() => false
    | ~FileRejected(e) => let
            val () = ingress_reject("note", e, "selftest_failed")
        in
            false
        end
end

fun leave_tab_is(s: &App_record >> _, idx: TabIx, name: string): bool = let
    val path = need_path_in(buf_cstr(s.vault), name)
    val same = tabs_idx_path_eq(s.tabs, idx, path)
    val () = buf_free(path)
in
    same
end

(* The first tab with the note holds text. *)
fun leave_text_is(s: &App_record >> _, name: string, text: string): bool = let
    val path = need_path_in(buf_cstr(s.vault), name)
    val expected = selftest_bound_text(text)
    var got: Buf = buf_make(16)
    val found = tabs_copy_doc_text(s.tabs, path, got)
    val same = found = 1 andalso buffer_equal_from(got, expected, 0)
    val () = buf_free(path)
    val () = buf_free(expected)
    val () = buf_free(got)
in
    same
end

(* Opens b.md in the shown tab the way chosen. *)
fun leave_go(pf: !Ingress | s: &App_record >> _, way: LeaveWay): void = let
    val path = need_path_in(buf_cstr(s.vault), "b.md")
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts1 = (
        case+ way of
        | LeaveByTree() => tree_open_replace_active(pf | s, ts0, path)
        | LeaveByLink() => let
                var anchor = buf_make(0)
                var target: TabIx = 0
                val opened = wiki_open_in_place(pf | s, ts0, s.active, anchor, path, 0, target)
                val () = buf_free(anchor)
            in
                opened
            end
        | LeaveByBack() => let
                val () = buf_free(path)
            in
                tabs_nav_step(pf | s, ts0, 0, NavBack)
            end
    ): Tabs
    val ph = s.tabs
    val () = s.tabs := ts1
in
    pending_work_publish(tabs_free(ph))
end

fun leave_type(pf: !Ingress | s: &App_record >> _, idx: TabIx, text: string): void = let
    var typed = selftest_bound_text(text)
    val () = buf_index_var(typed)
    val ts = tabs_ins_bytes(s.tabs, idx, typed)
    val () = s.tabs := ts
    val () = buf_unindex_var(typed)
    val () = buf_free(typed)
in
    app_tabs_sync(pf | s.tabs, idx)
end

(* The watcher told of one change of the note. *)
fun leave_told(pf: !Ingress | s: &App_record >> _, name: string): void = let
    val path = need_path_in(buf_cstr(s.vault), name)
    val xs = ChangesCons(path, ChangesNil())
    val () = external_apply(pf | s, xs, false)
in
    changes_free(xs)
end

(* One tab with a.md and unwritten edits in it; the way back leads to b.md. *)
fun leave_state(pf: !Ingress | root: string, way: LeaveWay): App_record = let
    val vault = need_path_in(root, "leave-vault")
    val () = leave_file(pf | vault, "a.md", "a\n")
    val () = leave_file(pf | vault, "b.md", "b\n")
    val a = need_path_in(buf_cstr(vault), "a.md")
    val b = need_path_in(buf_cstr(vault), "b.md")
    val tabs = app_tabs_open(pf | TNil(), buffer_clone(a))
    var s: App_record = selftest_app_make(pf | vault, tabs, ViewEdit())
    val () = (
        case+ way of
        | LeaveByTree() => ()
        | LeaveByLink() => ()
        | LeaveByBack() => let
                val hl = app_take_tab_hists(s)
                val () = tab_hist_free(hl)
                val hl = tab_hist_add(THNil(), b, 0LL, 0)
            in
                app_put_tab_hists(s, tab_hist_push(hl, 0, b, 0LL, 0, a, 0LL, 0))
            end
    ): void
    val () = buf_free(a)
    val () = buf_free(b)
    val () = leave_type(pf | s, 0, "yeni ")
in
    s
end

(* The history has not moved: nothing behind a tab opened from the tree or a link, b.md behind
   and nothing ahead on the way back. *)
fun leave_history_stays(s: &App_record >> _, way: LeaveWay): bool = let
    val back = tab_hist_can_back(s.tab_hists, 0)
    val ahead = tab_hist_can_forward(s.tab_hists, 0)
in
    case+ way of
    | LeaveByTree() => not(back) andalso not(ahead)
    | LeaveByLink() => not(back) andalso not(ahead)
    | LeaveByBack() => back andalso not(ahead)
end

fun leave_history_moved(s: &App_record >> _, way: LeaveWay): bool = let
    val back = tab_hist_can_back(s.tab_hists, 0)
    val ahead = tab_hist_can_forward(s.tab_hists, 0)
in
    case+ way of
    | LeaveByTree() => back andalso not(ahead)
    | LeaveByLink() => back andalso not(ahead)
    | LeaveByBack() => not(back) andalso ahead
end

(* The tab still shows a.md with its edits, the notice line says why. *)
fun leave_stayed(s: &App_record >> _, way: LeaveWay): bool = let
    val shown = leave_tab_is(s, 0, "a.md") andalso leave_text_is(s, "a.md", "yeni a\n")
    val told = buf_len(s.notice) > 0
in
    shown andalso told andalso leave_history_stays(s, way) andalso tabs_len(s.tabs) = 1
end

(* The edits are written before b.md takes the tab. *)
fun leave_writes(pf: !Ingress | root: string, way: LeaveWay): bool = let
    var s: App_record = leave_state(pf | root, way)
    val () = leave_go(pf | s, way)
    val wrote = leave_file_is(pf | s.vault, "a.md", "yeni a\n")
    val opened = leave_tab_is(s, 0, "b.md") andalso leave_text_is(s, "b.md", "b\n")
    val moved = leave_history_moved(s, way)
    val () = selftest_search_release(s)
in
    wrote andalso opened andalso moved
end

(* Another program changed a.md: neither text is lost, b.md is not opened. *)
fun leave_conflict(pf: !Ingress | root: string, way: LeaveWay): bool = let
    var s: App_record = leave_state(pf | root, way)
    val () = leave_file(pf | s.vault, "a.md", "disari\n")
    val () = leave_go(pf | s, way)
    val kept = leave_file_is(pf | s.vault, "a.md", "disari\n")
    val stayed = leave_stayed(s, way)
    (* the unsaved copy of the refused edits would be restored by the next case *)
    val () = app_save_everything(pf | s.notice, s.tabs, s.vault)
    val () = leave_file(pf | s.vault, "a.md", "yeni a\n")
    val () = leave_told(pf | s, "a.md")
    val () = selftest_search_release(s)
in
    kept andalso stayed
end

(* b.md cannot be opened. *)
fun leave_refused(pf: !Ingress | root: string, way: LeaveWay): bool = let
    var s: App_record = leave_state(pf | root, way)
    val () = leave_file_spoilt(pf | s.vault, "b.md")
    val () = leave_go(pf | s, way)
    val stayed = leave_stayed(s, way)
    val () = app_save_everything(pf | s.notice, s.tabs, s.vault)
    val () = selftest_search_release(s)
in
    stayed
end

fun leave_way(pf: !Ingress | root: string, way: LeaveWay): bool = let
    val writes = leave_writes(pf | root, way)
    val conflict = leave_conflict(pf | root, way)
    val refused = leave_refused(pf | root, way)
    val () = println!(
        "event=open_in_place way=",
        leave_way_name(way),
        " writes=",
        writes,
        " conflict_stays=",
        conflict,
        " refused_stays=",
        refused
    )
in
    writes andalso conflict andalso refused
end

(* An untitled tab with text gets its file first. *)
fun leave_untitled(pf: !Ingress | root: string): bool = let
    var s: App_record = leave_state(pf | root, LeaveByTree())
    val old = s.tabs
    val () =
        s.tabs :=
            app_tabs_put(tabs_add(TNil(), doc_open(), buf_make(0), selftest_bound_text("adsiz")))
    val () = app_save_everything(pf | s.notice, old, s.vault)
    val () = pending_work_publish(tabs_free(old))
    val () = leave_type(pf | s, 0, "metin\n")
    val () = leave_go(pf | s, LeaveByTree())
    val wrote = leave_file_is(pf | s.vault, "adsiz.md", "metin\n")
    val opened = leave_tab_is(s, 0, "b.md")
    val gone = selftest_bound_remove_file(pf | buf_cstr(s.vault), "adsiz.md")
    val () = selftest_search_release(s)
in
    wrote andalso opened andalso gone
end

fun leave_caret_first(s: &App_record >> _, idx: TabIx): void = let
    val ts = tabs_set_caret(s.tabs, idx, 0)
in
    s.tabs := ts
end

(* a.md in both panes, edited and left on the right: the left one stays and takes the new text
   when the change is told. *)
fun leave_split(pf: !Ingress | root: string): bool = let
    var s: App_record = leave_state(pf | root, LeaveByTree())
    val () = app_save_everything(pf | s.notice, s.tabs, s.vault)
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts = app_tabs_put(tabs_clone_tab(ts0, 0))
    val () = app_sync_tab_hists(s, ts)
    val ph = s.tabs
    val () = s.tabs := ts
    val () = pending_work_publish(tabs_free(ph))
    val () = sync_tab_pane(s.tab_pane, 2)
    val () = tab_pane_put(s.tab_pane, 1, 1)
    val () = (s.split := On; s.righti := 1; s.focus := On)
    val () = leave_caret_first(s, 1)
    val () = leave_type(pf | s, 1, "sag ")
    val () = leave_go(pf | s, LeaveByTree())
    val wrote = leave_file_is(pf | s.vault, "a.md", "sag yeni a\n")
    val opened = leave_tab_is(s, 0, "a.md") andalso leave_tab_is(s, 1, "b.md")
    val () = leave_told(pf | s, "a.md")
    val told = leave_text_is(s, "a.md", "sag yeni a\n")
    val () = selftest_search_release(s)
in
    wrote andalso opened andalso told
end

(* The vault watched for real: a watcher that tells of every change. *)
fun leave_watch(pf: !Ingress | s: &App_record >> _): void = let
    val () = selftest_watcher_open(pf | s)
in
    ingress_watch_tree(pf | s.watch, s.vault)
end

fun leave_doc_id(s: &App_record >> _): ptr = (search_doc_stamp_of(s.tabs, 0)).document

(* b.md takes the tab and the way back brings a.md: the document it was, nothing loaded. *)
fun leave_reuses(pf: !Ingress | root: string): bool = let
    var s: App_record = leave_state(pf | root, LeaveByTree())
    val () = leave_watch(pf | s)
    val before = leave_doc_id(s)
    val () = leave_go(pf | s, LeaveByTree())
    val between = leave_doc_id(s)
    val () = performance_enable(1)
    val () = performance_reset()
    val () = leave_go(pf | s, LeaveByBack())
    val loaded = performance_value(PERF_DOCUMENT_LOADS)
    val () = performance_enable(0)
    val same = leave_doc_id(s) = before andalso between <> before
    val text = leave_text_is(s, "a.md", "yeni a\n")
    val () = selftest_search_release(s)
in
    same andalso text andalso loaded = 0ULL
end

fun selftest_open_in_place(pf: !Ingress | root: string): natLte(1) = let
    val made = selftest_bound_dir(pf | root, "leave-vault")
    val tree = leave_way(pf | root, LeaveByTree())
    val link = leave_way(pf | root, LeaveByLink())
    val back = leave_way(pf | root, LeaveByBack())
    val untitled = leave_untitled(pf | root)
    val split = leave_split(pf | root)
    val reused = leave_reuses(pf | root)
    val () =
        println!("event=open_in_place untitled=", untitled, " split=", split, " reused=", reused)
    val ok = made andalso tree andalso link andalso back andalso untitled andalso split
in
    if ok andalso reused then 1 else 0
end
