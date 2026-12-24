(* The watcher tells of the saves of this program too (note_replace_now): such a change reads no note
   again and leaves the tree and the search as they are, and every change of another program, one
   right after a save too, is still seen. The vault is that of selftest_open_in_place, watched for
   real. *)
fun own_watch(pf: !Ingress | s: &App_record >> _): void = let
    val () = leave_watch(pf | s)
    val idle = s.copies
    val () = s.copies := ingress_watch_open(pf | )
    val () = ingress_watch_close(idle)
in
    ingress_watch_copies(pf | s.copies)
end

(* Nothing is left to be told. *)
fun own_settled(s: &App_record >> _): void = let
    val () = s.treedirty := Off
in
    s.answers_stale := false
end

(* One tab with a.md, no unwritten edit. *)
fun own_state(pf: !Ingress | root: string): App_record = let
    var s: App_record = leave_state(pf | root, LeaveByTree())
    val () = app_save_everything(pf | s.notice, s.tabs, s.vault)
    val () = own_watch(pf | s)
    val () = own_settled(s)
in
    s
end

fun own_edit(pf: !Ingress | s: &App_record >> _, text: string): void = let
    val () = leave_caret_first(s, 0)
in
    leave_type(pf | s, 0, text)
end

fun own_save(pf: !Ingress | s: &App_record >> _): bool =
    (app_tab_save(pf | s.notice, s.tabs, 0)).saved

fun own_conflict(s: &App_record >> _): DocConflict =
    case+ s.tabs of
    | TNil() => DocInSync
    | TCons(doc, _, _, _, _) => doc_conflict(doc)

fun is_conflicted(c: DocConflict): bool =
    case+ c of
    | DocConflicted() => true
    | DocInSync() => false
    | DocRemoved() => false
    | DocPostponed() => false

(* The save is told: the frame is drawn, nothing is read or listed again. *)
fun own_reads_nothing(pf: !Ingress | s: &App_record >> _): bool = let
    val () = own_edit(pf | s, "bir ")
    val saved = own_save(pf | s)
    val () = performance_enable(1)
    val () = performance_reset()
    val told = watch_poll(pf | s)
    val reads = performance_value(PERF_FILE_READS)
    val () = performance_enable(0)
in
    saved andalso told andalso reads = 0ULL andalso is_off(s.treedirty) andalso not(s.answers_stale)
end

(* A tree in the order of change lists again after a save. *)
fun own_reorders(pf: !Ingress | s: &App_record >> _): bool = let
    val sort = s.tree_sort
    val () = s.tree_sort := SortModifiedNew
    val () = own_edit(pf | s, "sirali ")
    val saved = own_save(pf | s)
    val told = watch_poll(pf | s)
    val dirty = is_on(s.treedirty)
    val () = s.tree_sort := sort
    val () = own_settled(s)
in
    saved andalso told andalso dirty
end

(* Another program writes right after the save, before the watcher is asked. *)
fun own_then_foreign(pf: !Ingress | s: &App_record >> _): bool = let
    val () = own_edit(pf | s, "iki ")
    val saved = own_save(pf | s)
    val () = leave_file(pf | s.vault, "a.md", "disari\n")
    val told = watch_poll(pf | s)
    val seen = leave_text_is(s, "a.md", "disari\n") andalso is_on(s.treedirty)
    val () = own_settled(s)
in
    saved andalso told andalso seen
end

(* Another program's file, made outside the vault, moved over the note right after the save. *)
fun own_moved_over(pf: !Ingress | s: &App_record >> _, root: string): bool = let
    val () = own_edit(pf | s, "uc ")
    val saved = own_save(pf | s)
    val outside = need_path(root)
    val () = leave_file(pf | outside, "disarida.md", "araya giren\n")
    val () = buf_free(outside)
    val from = need_path_in(root, "disarida.md")
    val note = need_path_in(buf_cstr(s.vault), "a.md")
    val moved =
        ingress_told("selftest", answer_done(ingress_answer(pf | NeedOp(FsRename(from, note)))))
    val told = watch_poll(pf | s)
    val seen = leave_text_is(s, "a.md", "araya giren\n")
    val () = own_settled(s)
in
    saved andalso moved andalso told andalso seen
end

(* Edits go on after the save and another program writes: a conflict, neither text lost. *)
fun own_then_conflict(pf: !Ingress | s: &App_record >> _): bool = let
    val () = own_edit(pf | s, "dort ")
    val saved = own_save(pf | s)
    val () = own_edit(pf | s, "bes ")
    val () = leave_file(pf | s.vault, "a.md", "baskasi\n")
    val told = watch_poll(pf | s)
    val conflicted = is_conflicted(own_conflict(s))
    val refused = not(own_save(pf | s))
    val kept = leave_file_is(pf | s.vault, "a.md", "baskasi\n")
    val mine = leave_text_is(s, "a.md", "bes dort araya giren\n")
    (* back to one text for the next case *)
    val () = leave_file(pf | s.vault, "a.md", "bes dort araya giren\n")
    val again = watch_poll(pf | s)
    val () = own_settled(s)
in
    saved andalso told andalso conflicted andalso refused andalso kept andalso mine andalso again
end

(* A note first written is a new file: the tree lists again. *)
fun own_new_file(pf: !Ingress | s: &App_record >> _): bool = let
    val gone = selftest_bound_remove_file(pf | buf_cstr(s.vault), "a.md")
    val told = watch_poll(pf | s)
    val () = own_settled(s)
    val () = app_save_everything(pf | s.notice, s.tabs, s.vault)
    val () = own_edit(pf | s, "alti ")
    val ts0 = s.tabs
    val () = s.tabs := app_tabs_ensure_paths(pf | s.notice, ts0, s.vault)
    val again = watch_poll(pf | s)
    val listed = is_on(s.treedirty)
    val () = own_settled(s)
in
    gone andalso told andalso again andalso listed
end

(* Dropped changes: the stamp of the last save is forgotten. *)
fun own_forgets(pf: !Ingress | s: &App_record >> _): bool = let
    val () = own_edit(pf | s, "yedi ")
    val saved = own_save(pf | s)
    val () = own_writes_forget(s)
    val told = watch_poll(pf | s)
    val listed = is_on(s.treedirty)
    val () = own_settled(s)
in
    saved andalso told andalso listed
end

(* The first tab with a.md holds what the file holds. *)
fun own_tab_is_file(pf: !Ingress | s: &App_record >> _): bool = let
    val path = need_path_in(buf_cstr(s.vault), "a.md")
    var got: Buf = buf_make(16)
    val found = tabs_copy_doc_text(s.tabs, path, got)
    val on_disk = ingress_read_file(pf | buf_cstr(path), 4096)
    val same = (
        case+ on_disk of
        | ~FileBytes(b) => let
                val same = buffer_equal_from(b, got, 0)
                val () = buf_free(b)
            in
                same
            end
        | ~FileMissing() => false
        | ~FileRejected(e) => let
                val () = ingress_reject("note", e, "selftest_failed")
            in
                false
            end
    ): bool
    val () = buf_free(path)
    val () = buf_free(got)
in
    found = 1 andalso same
end

(* The note in two tabs: the save of one brings the other its text. *)
fun own_two_tabs(pf: !Ingress | s: &App_record >> _): bool = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts = app_tabs_put(tabs_clone_tab(ts0, 0))
    val ph = s.tabs
    val () = s.tabs := ts
    val () = pending_work_publish(tabs_free(ph))
    val () = leave_caret_first(s, 1)
    val () = leave_type(pf | s, 1, "sekiz ")
    val r = app_tab_save(pf | s.notice, s.tabs, 1)
    val told = watch_poll(pf | s)
    val old = s.tabs
    val () = s.tabs := app_tab_let_go(old, 1, On)
    val () = own_settled(s)
    val both = own_tab_is_file(pf | s)
in
    r.saved andalso told andalso both
end

(* A tab left with edits: its document stays in the store when its own save is told, and goes when
   another program changes the note. *)
fun own_kept_document(pf: !Ingress | s: &App_record >> _): bool = let
    val () = own_edit(pf | s, "dokuz ")
    val () = leave_go(pf | s, LeaveByTree())
    val told = watch_poll(pf | s)
    val kept = closed_docs_count(s.closed)
    val quiet = is_off(s.treedirty)
    val () = leave_file(pf | s.vault, "a.md", "geri\n")
    val again = watch_poll(pf | s)
    val left = closed_docs_count(s.closed)
    val () = leave_go(pf | s, LeaveByBack())
    val seen = leave_text_is(s, "a.md", "geri\n")
in
    told andalso kept = 1 andalso quiet andalso again andalso left = 0 andalso seen
end

(* The save of a note without edits, as Ctrl+S and closing its tab ask for it: the note is not read;
   one that is gone is written again, and one that cannot be read does not hold its tab. *)
fun own_clean_save(pf: !Ingress | root: string): bool = let
    var s: App_record = leave_state(pf | root, LeaveByTree())
    val () = app_save_everything(pf | s.notice, s.tabs, s.vault)
    val () = performance_enable(1)
    val () = performance_reset()
    val saved = own_save(pf | s)
    val reads = performance_value(PERF_FILE_READS)
    val writes = performance_value(PERF_FILE_WRITES)
    val () = performance_enable(0)
    val gone = selftest_bound_remove_file(pf | buf_cstr(s.vault), "a.md")
    val again = own_save(pf | s)
    val back = own_tab_is_file(pf | s)
    val moved = selftest_bound_remove_file(pf | buf_cstr(s.vault), "a.md")
    (* a folder of that name is there and no note can be read from it *)
    val made = selftest_bound_dir(pf | buf_cstr(s.vault), "a.md")
    val let_go = own_save(pf | s)
    val clear = selftest_bound_remove_dir(pf | buf_cstr(s.vault), "a.md")
    val () = selftest_search_release(s)
    val quiet = saved andalso reads = 0ULL andalso writes = 0ULL
in
    quiet
        andalso gone
        andalso again
        andalso back
        andalso moved
        andalso made
        andalso let_go
        andalso clear
end

fun own_is_partial(state: SearchState): bool =
    case+ state of
    | SEARCH_PARTIAL() => true
    | SEARCH_IDLE() => false
    | SEARCH_RUNNING() => false
    | SEARCH_UNAVAILABLE() => false

(* A vault search: its rows (0 when it did not end). asked is what its start asked of the file
   system: the pattern's case map, and the listing of the vault when it is listed. *)
fun own_query(pf: !Ingress | s: &App_record >> _, text: string, asked: &ullint >> _): Nat = let
    val () = s.scope := SEARCH_SCOPE_VAULT
    val () = s.side := SideSearch
    val () = buffer_clear(s.query)
    val () = buffer_append_string(s.query, text)
    val () = performance_enable(1)
    val () = performance_reset()
    val () = search_job_begin(pf | s)
    val () = asked := performance_value(PERF_FS_METADATA)
    val () = performance_enable(0)
in
    if selftest_search_drain(pf | 100, s) then
        s.hn
    else
        0
end

(* The files of the vault are listed once for the queries of an unchanged vault. A save of this
   program keeps the list and its text is found; a new file of another program is found by the next
   query; the mark of a list that was cut stays with it. *)
fun own_catalog(pf: !Ingress | root: string): bool = let
    var s: App_record = own_state(pf | root)
    var first: ullint = 0ULL
    var second: ullint = 0ULL
    var third: ullint = 0ULL
    var fourth: ullint = 0ULL
    var fifth: ullint = 0ULL
    val none = own_query(pf | s, "zurafa", first)
    val still = own_query(pf | s, "zurafa", second)
    val () = own_edit(pf | s, "zurafa ")
    val saved = own_save(pf | s)
    val told = watch_poll(pf | s)
    val mine = own_query(pf | s, "zurafa", third)
    val () = leave_file(pf | s.vault, "yeni-dosya.md", "bir zurafa daha\n")
    val again = watch_poll(pf | s)
    val both = own_query(pf | s, "zurafa", fourth)
    val whole = not(own_is_partial(s.search_state))
    val () = s.search_catalog := CatalogCut
    val same = own_query(pf | s, "zurafa", fifth) = both
    val cut = whole andalso own_is_partial(s.search_state)
    val clear = selftest_bound_remove_file(pf | buf_cstr(s.vault), "yeni-dosya.md")
    val () = selftest_search_release(s)
    val () = println!(
        "event=search_catalog asked=",
        first,
        ",",
        second,
        ",",
        third,
        ",",
        fourth,
        ",",
        fifth,
        " rows=",
        none,
        ",",
        still,
        ",",
        mine,
        ",",
        both,
        " cut=",
        cut
    )
    val listed = first > second andalso fourth > second
    val kept = third = second andalso fifth = second
    val found = none = 0 andalso still = 0 andalso mine > 0 andalso both > mine
    val steps = saved andalso told andalso again andalso same andalso clear
in
    listed andalso kept andalso found andalso steps andalso cut
end

fun selftest_own_write(pf: !Ingress | root: string): natLte(1) = let
    var s: App_record = own_state(pf | root)
    val quiet = own_reads_nothing(pf | s)
    val reorders = own_reorders(pf | s)
    val foreign = own_then_foreign(pf | s)
    val moved = own_moved_over(pf | s, root)
    val conflict = own_then_conflict(pf | s)
    val fresh = own_new_file(pf | s)
    val forgets = own_forgets(pf | s)
    val two = own_two_tabs(pf | s)
    val kept = own_kept_document(pf | s)
    val () = selftest_search_release(s)
    val clean = own_clean_save(pf | root)
    val catalog = own_catalog(pf | root)
    val () = println!(
        "event=own_write quiet=",
        quiet,
        " reorders=",
        reorders,
        " foreign=",
        foreign,
        " moved=",
        moved,
        " conflict=",
        conflict,
        " new_file=",
        fresh,
        " forgets=",
        forgets,
        " two_tabs=",
        two,
        " kept=",
        kept,
        " clean=",
        clean
    )
    val seen = quiet andalso reorders andalso foreign andalso moved andalso conflict
in
    if seen andalso fresh andalso forgets andalso two andalso kept andalso clean andalso catalog
    then
        1
    else
        0
end
