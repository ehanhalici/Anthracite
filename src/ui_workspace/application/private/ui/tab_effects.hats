(* The shell side of the tab list's effects (ui_tab.sats, Ingress phase 6): each request the
   tab list returns is answered through the door and handed back to it. The tab list
   decides what to read or write; this file only runs the requests. *)

(* Whether a tab was put in the list, or the list is as it was. *)
datavtype TabPlaced =
    | TabShown of (Tabs)
    | TabKept of (Tabs)

(* What a put came to; a tab refused at TABS_MAX is logged here, with the text the tab list logged
   itself before. A document whose tab another took is let go. *)
fun app_tab_placed(r: TabsPut): TabPlaced =
    case+ r of
    | ~TabsPutDone(ts) => TabShown(ts)
    | ~TabsPutReplaced(ts, doc, path) => let
            val () = pending_work_publish(doc_free(doc))
            val () = buf_free(path)
        in
            TabShown(ts)
        end
    | ~TabsPutNone(ts, left) => let
            val () = pending_work_publish(left)
        in
            TabKept(ts)
        end
    | ~TabsPutFull(ts, left) => let
            val () = pending_work_publish(left)
            val () = println!("event=tab_open status=rejected reason=tab_limit limit=", TABS_MAX)
        in
            TabKept(ts)
        end

fun tab_placed_list(r: TabPlaced): Tabs =
    case+ r of
    | ~TabShown(ts) => ts
    | ~TabKept(ts) => ts

(* The tab list after a put. *)
fun app_tabs_put(r: TabsPut): Tabs = tab_placed_list(app_tab_placed(r))

(* A note for a tab at idx: loaded, its load logged, then put in the list. A note that is there
   but was not loaded is reported (doc_load) and opens nothing, so an empty document is never
   saved over it; a missing note opens an empty document for the new file. *)
fun tabs_put_note(ts: Tabs, idx: TabIx, path: Buf, r: NoteRead): TabsPut = let
    var doc: Doc = doc_open()
    val load = doc_load_read(doc, buffer_c_string(path), r)
    val () =
        if doc_load_log(buffer_c_string(path), load) then
            ()
        else (
            case+ load of
            | DocLoaded() => ()
            | DocLoadMissing() => ()
            | DocLoadRejected(e) => note_fault_log(NoteNotLoaded(), buffer_c_string(path))
        )
    val () = doc_work_publish(doc)
    val dd = doc
in
    tabs_open_loaded(ts, idx, path, dd, load)
end

(* Image or note: by the name, or by the file's first bytes when the name cannot tell. *)
fun app_is_image(pf: !Ingress | path: !Buf): bool =
    case+ image_by_name(path) of
    | ~Some_vt(known) => known
    | ~None_vt() => image_by_state(
            path,
            answer_note_state(ingress_answer(pf | NeedNoteState(need_path_of(path), true)))
        )

(* A path whose tab holds a note's text (not an image, not untitled). *)
fun note_has_path(pf: !Ingress | path: !Buf): bool =
    buf_len(path) > 0 andalso not(app_is_image(pf | path))

(* A document whose tab another note took goes to the store of the closed ones: a note whose text is
   all on disk (app_tab_leave). *)
fun app_replaced_keep(pf: !Ingress | doc: Doc, path: Buf, kept: &ClosedDocs >> _): void =
    if closed_docs_on(kept) andalso doc_unsaved_at(doc) = 0LL andalso note_has_path(pf | path)
    then let
        val () = pending_work_publish(closed_docs_keep(
            kept,
            doc,
            path,
            ingress_answer(pf | NeedStamp(need_path_of(path)))
        ))
    in
        buf_free(path)
    end else let
        val () = pending_work_publish(doc_free(doc))
    in
        buf_free(path)
    end

(* What a put came to, for an open with a store (app_tab_placed otherwise). *)
fun app_tab_placed_kept(pf: !Ingress | r: TabsPut, kept: &ClosedDocs >> _): TabPlaced =
    case+ r of
    | ~TabsPutReplaced(ts, doc, path) => let
            val () = app_replaced_keep(pf | doc, path, kept)
        in
            TabShown(ts)
        end
    | ~TabsPutDone(ts) => TabShown(ts)
    | ~TabsPutNone(ts, left) => app_tab_placed(TabsPutNone(ts, left))
    | ~TabsPutFull(ts, left) => app_tab_placed(TabsPutFull(ts, left))

(* How far an open came without a note's text: to its end (an image, a kept document), or to the
   note as it was read, for the tab of path. *)
datavtype TabReach =
    | TabReachedEnd of (TabPlaced)
    | TabReachedNote of (Tabs, Buf, NoteRead)

(* The open loop: the index of TabOpen(s) falls with each request. *)
fun app_tab_open_run{s:nat} .<s>. (
    pf: !Ingress | ts: Tabs,
    idx: TabIx,
    path: Buf,
    step: TabOpen(s),
    reuse: Toggle,
    kept: &ClosedDocs >> _
): TabReach =
    case+ step of
    | ~TabOpenCheck(n) => (
            case+ tabs_open_checked(ts, idx, path, reuse, ingress_answer(pf | n)) of
            | ~TabOpenedDone(r) => TabReachedEnd(app_tab_placed_kept(pf | r, kept))
            | ~TabOpenedAsk(ts2, path2, next) =>
                app_tab_open_run(pf | ts2, idx, path2, next, reuse, kept)
        )
    | ~TabOpenKept(n) => let
            var left: PendingWork = pending_work_none()
            val opened = tabs_open_kept_stamped(ts, idx, path, kept, ingress_answer(pf | n), left)
            val () = pending_work_publish(left)
        in
            case+ opened of
            | ~TabOpenedDone(r) => TabReachedEnd(app_tab_placed_kept(pf | r, kept))
            | ~TabOpenedAsk(ts2, path2, next) =>
                app_tab_open_run(pf | ts2, idx, path2, next, reuse, kept)
        end
    | ~TabOpenNote(n) => TabReachedNote(ts, path, answer_note(ingress_answer(pf | n)))

(* The open of path at idx (replacing tab idx, appended past the end) up to the note's text. A store
   that keeps closed documents lends one when its file is unchanged; not for a note some tab shows,
   which may hold newer text than the file. *)
fun app_tab_reach(
    pf: !Ingress | ts: Tabs,
    idx: TabIx,
    path: Buf,
    kept: &ClosedDocs >> _
): TabReach = let
    val reuse = toggle_of(closed_docs_on(kept) andalso tabs_find_path(ts, path) < 0)
    val step = tab_open_plan(path, reuse)
in
    app_tab_open_run(pf | ts, idx, path, step, reuse, kept)
end

fun app_tabs_open_kept(pf: !Ingress | ts: Tabs, path: Buf, kept: &ClosedDocs >> _): Tabs =
    case+ app_tab_reach(pf | ts, ~1, path, kept) of
    | ~TabReachedEnd(r) => tab_placed_list(r)
    | ~TabReachedNote(ts2, path2, r) => app_tabs_put(tabs_put_note(ts2, ~1, path2, r))

(* An open that reuses no kept document. *)
fun app_tabs_open(pf: !Ingress | ts: Tabs, path: Buf): Tabs = let
    var none = closed_docs_make(Off)
    val r = app_tabs_open_kept(pf | ts, path, none)
    val () = pending_work_publish(closed_docs_free(none))
in
    r
end

(* The notice line becomes the message and the name it is about. *)
fun notice_put(notice: &Buf >> _, message: string, name: !Buf): void = let
    val () = buffer_clear(notice)
    val () = buffer_append_string(notice, message)
in
    buffer_append_all(notice, name)
end

(* The same with the name of the note at path. *)
fun external_notice(notice: &Buf >> _, message: string, path: !Buf): void = let
    var name: Buf = buf_make(128)
    val () = base_name(path, name)
    val () = notice_put(notice, message, name)
in
    buf_free(name)
end

(* What a save did: whether the tab's text is safe on disk (nothing to write counts), and
   whether the tab is an image. *)
typedef TabSaved = @{
    saved = bool,
    image = bool
}

(* ---- The note on disk ------------------------------------------------------------

   An edit is written to the note's unsaved copy only (os_linux/files_place.sats); the note itself is written
   the settings' autosave delay after the last edit, or by Ctrl+S, closing the tab, leaving
   the vault or quitting. While edits are unwritten the document keeps what the note held when
   they began (its base). A write never replaces a change another program made meanwhile:
   the note is read first, and if it is neither the base nor the editor's text the tab is
   marked in conflict instead and the three-way merge asks the user. *)
(* The pause after the last edit before a note is written, as the settings choose it. *)
fun autosave_ns(seconds: OptValue): Duration = llint_of_int(seconds) * 1000000000LL

fun ms_ns(ms: OptValue): Duration = llint_of_int(ms) * 1000000LL

fun note_disk(pf: !Ingress | path: !Buf): FileRead =
    ingress_read_file(pf | buffer_c_string(path), INGRESS_NOTE_MAX_BYTES)

fun note_write_bytes(pf: !Ingress | to: WriteTo, path: !Buf, b: !Buf): Effected =
    answer_written(ingress_answer(pf | NeedWrite(to, need_path_of(path), need_path_of(b))))

(* The note's base for the edits that begin now: what it holds (empty when it is not there
   yet). A copy is kept beside the unsaved copy, for a restart before the next write. *)
fun note_begin_unsaved{n,t:nat}(pf: !Ingress | doc: !DocOf(n, t), path: !Buf): void = let
    val base = (
        case+ note_disk(pf | path) of
        | ~FileBytes(b) => b
        | ~FileMissing() => buf_make(1)
        | ~FileRejected(e) => let
                val () = ingress_reject("note_base", e, "empty_base")
            in
                buf_make(1)
            end
    ): Buf
    val () =
        case+ note_write_bytes(pf | WriteNoteBase(), path, base) of
        | ~EffectDone() => ()
        | ~EffectFailed(_) => note_fault_log(NoteBaseNotKept(), buffer_c_string(path))
in
    doc_set_base(doc, base)
end

(* The base kept before a restart, else what the note holds now. *)
fun note_restored_base(pf: !Ingress | path: !Buf): Buf =
    case+ answer_note_base(ingress_answer(pf | NeedNoteBase(need_path_of(path)))) of
    | ~FileBytes(b) => b
    | ~FileMissing() => (
            case+ note_disk(pf | path) of
            | ~FileBytes(b) => b
            | ~FileMissing() => buf_make(1)
            | ~FileRejected(e) => buf_make(1)
        )
    | ~FileRejected(e) => buf_make(1)

(* Unwritten edits restored from the unsaved copy: in conflict when the note is neither
   their base nor their text. *)
fun note_check_restored{n,t:nat}(pf: !Ingress | doc: !DocOf(n, t), path: !Buf): void =
    case+ note_disk(pf | path) of
    | ~FileMissing() => ()
    | ~FileRejected(e) => ingress_reject("note_check", e, "kept")
    | ~FileBytes(b) => let
            val () =
                if doc_text_equals(doc, b) orelse doc_base_equals(doc, b) then
                    ()
                else
                    doc_set_conflict(doc, DocConflicted)
        in
            buf_free(b)
        end

(* A freshly loaded document: whether it came from an unsaved copy. *)
fun note_adopt{n,t:nat}(pf: !Ingress | doc: !DocOf(n, t), path: !Buf, now: Instant): void =
    if doc_adopted(doc) then
        ()
    else if not(note_has_path(pf | path)) then
        doc_set_adopted(doc)
    else let
        val state = answer_note_state(ingress_answer(pf | NeedNoteState(need_path_of(path), false)))
        val () =
            if state.shadow then let
                val () = doc_set_base(doc, note_restored_base(pf | path))
                val () = doc_set_unsaved(doc, now)
            in
                note_check_restored(pf | doc, path)
            end else
                ()
    in
        doc_set_adopted(doc)
    end

(* After an edit: only the unsaved copy is written; the pause before the note's own write
   starts again. An untitled tab has nothing to write yet, its edits are only counted. *)
fun note_edited{n,t:nat}(pf: !Ingress | doc: !DocOf(n, t), path: !Buf, now: Instant): void =
    if buf_len(path) > 0 andalso app_is_image(pf | path) then
        ()
    else if buf_len(path) <= 0 then
        doc_set_unsaved(doc, now)
    else let
        val () = note_adopt(pf | doc, path, now)
        val () =
            if doc_unsaved_at(doc) = 0LL then
                note_begin_unsaved(pf | doc, path)
            else
                ()
        val () = doc_set_unsaved(doc, now)
    in
        case+ doc_saved(ingress_answer(
            pf | doc_save_need(doc, buffer_c_string(path), WriteNoteShadow())
        )) of
        | ~EffectDone() => ()
        | ~EffectFailed(_) => note_fault_log(NoteCopyNotKept(), buffer_c_string(path))
    end

(* Whether the changes a write makes are told as this program's: a note that was not there is a new
   file to the tree and the search, so its change is told as any other. *)
fun was_there(was: !NoteWas): bool =
    case+ was of
    | NoteWasBytes(_) => true
    | NoteWasAbsent() => false

(* The note written, over what it held when it was compared (was) and nothing else. The changes the
   watcher will tell of are then this write, known by the stamp of the file written
   (doc_own_write_hold). A note another program changed or removed since is left as it is, and its
   tab says so. When the note has the new text and what another program wrote in between is in a note of
   its own, nothing is in conflict: the notice line names that note. *)
fun note_replace_now{n,t:nat}(
    pf: !Ingress | notice: &Buf >> _,
    doc: !DocOf(n, t),
    n: Need(nk_write),
    was: NoteWas
): bool = let
    val over = was_there(was)
in
    case+ answer_replaced(ingress_answer(pf | need_replace(n, was))) of
    | ~NoteReplaceDone(stamp, changes) => let
            val () = doc_mark_saved(doc)
            val () =
                if over then
                    doc_own_write_hold(doc, stamp, changes)
                else
                    ()
        in
            true
        end
    | ~NoteReplaceBoth(stamp, changes, kept) => let
            val () = doc_mark_saved(doc)
            val () = doc_own_write_hold(doc, stamp, changes)
            val () = external_notice(notice, "Başka programın metni kurtarıldı: ", kept)
            val () = buf_free(kept)
        in
            true
        end
    | ~NoteReplaceForeign() => let
            val () = doc_set_conflict(doc, DocConflicted)
        in
            false
        end
    | ~NoteReplaceGone() => let
            val () = doc_set_conflict(doc, DocRemoved)
        in
            false
        end
    | ~NoteReplaceFailed(e) => let
            val () = ingress_reject("note_save", e, "not_written")
        in
            false
        end
end

(* Who asks for a note write: an explicit save (Ctrl+S, a save of every tab) may bring back a
   note another program changed or removed; any other save is guarded and leaves it. *)
datatype NoteWrite =
      WriteExplicit
    | WriteGuarded

fun is_write_guarded(w: NoteWrite): bool =
    case+ w of
    | WriteExplicit() => false
    | WriteGuarded() => true

(* Which plan a tab save runs: the save of one tab, or the flush of the tab list. *)
datatype SaveRun =
      RunSave
    | RunFlush

(* The write a save plan asks for, guarded: nothing for a document without unwritten edits
   whose note is there (it is not read: there is nothing to compare); no write over another
   program's change (conflict) or over a note it removed, unless explicit (Ctrl+S) asks to bring
   it back. *)
fun note_guarded_write{n,t:nat}(
    pf: !Ingress | notice: &Buf >> _,
    doc: !DocOf(n, t),
    path: !Buf,
    n: Need(nk_write),
    mode: NoteWrite
): bool = let
    val () = note_adopt(pf | doc, path, ingress_now(pf | ))
    val removed = (
        case+ doc_conflict(doc) of
        | DocRemoved() => true
        | DocInSync() => false
        | DocConflicted() => false
        | DocPostponed() => false
    ): bool
    val held = (
        case+ doc_conflict(doc) of
        | DocConflicted() => true
        | DocPostponed() => true
        | DocInSync() => false
        | DocRemoved() => false
    ): bool
in
    if held then let
        val () =
            case+ mode of
            | WriteExplicit() => doc_set_conflict(doc, DocConflicted)
            | WriteGuarded() => ()
        val () = need_free(n)
    in
        false
    end else if removed andalso is_write_guarded(mode) then let
        val () = need_free(n)
    in
        doc_unsaved_at(doc) = 0LL
    end else if doc_unsaved_at(doc) = 0LL andalso ingress_exists(pf | buffer_c_string(path))
    then let
        val () = need_free(n)
    in
        true
    end else
        case+ note_disk(pf | path) of
        | ~FileMissing() => let
                var base: Buf = buf_make(1)
                val () = doc_base_copy(doc, base)
                val existed = buf_len(base) > 0
                val () = buf_free(base)
            in
                if existed andalso is_write_guarded(mode) then let
                    val () = doc_set_conflict(doc, DocRemoved)
                    val () = need_free(n)
                in
                    false
                end else
                    note_replace_now(pf | notice, doc, n, NoteWasAbsent())
            end
        | ~FileRejected(e) => let
                val () = ingress_reject("note_save", e, "not_written")
                val () = need_free(n)
            in
                false
            end
        | ~FileBytes(b) => let
                (* a note without edits that came back since it was looked for *)
                val clean = doc_unsaved_at(doc) = 0LL
                val same = doc_text_equals(doc, b)
                val based = doc_base_equals(doc, b)
            in
                if clean then let
                    val () = buf_free(b)
                    val () = need_free(n)
                in
                    true
                end else if same orelse based then
                    note_replace_now(pf | notice, doc, n, NoteWasBytes(b))
                else let
                    val () = buf_free(b)
                    val () = doc_set_conflict(doc, DocConflicted)
                    val () = need_free(n)
                in
                    false
                end
            end
end

fun note_write_at{k,i:nat} .<k>. (
    pf: !Ingress | notice: &Buf >> _,
    ts: !TabList(k),
    idx: int(i),
    n: Need(nk_write),
    mode: NoteWrite
): bool =
    case+ ts of
    | TNil() => let
            val () = need_free(n)
        in
            false
        end
    | TCons(doc, path, _, _, rest) =>
        if idx = 0 then
            note_guarded_write(pf | notice, doc, path, n, mode)
        else
            note_write_at(pf | notice, rest, arith_sub(idx, 1), n, mode)

(* A negative index names no tab: nothing is written. *)
fun note_write_ix{k:nat}(
    pf: !Ingress | notice: &Buf >> _,
    ts: !TabList(k),
    idx: TabIx,
    n: Need(nk_write),
    mode: NoteWrite
): bool =
    if idx >= 0 then
        note_write_at(pf | notice, ts, idx, n, mode)
    else let
        val () = need_free(n)
    in
        false
    end

fun app_note_write(
    pf: !Ingress | notice: &Buf >> _,
    ts: !Tabs,
    idx: TabIx,
    n: Need(nk_write),
    mode: NoteWrite
): bool = let
    val ok = note_write_ix(pf | notice, ts, idx, n, mode)
    val () =
        if ok then
            ()
        else
            println!("event=note_save status=deferred index=", idx)
in
    ok
end

(* The write a run asks for: explicit only for a flush of every tab. *)
fun save_run_write(run: SaveRun, all: Toggle): NoteWrite =
    case+ run of
    | RunSave() => WriteGuarded
    | RunFlush() =>
        case+ all of
        | On() => WriteExplicit
        | Off() => WriteGuarded

fun app_tab_save_run(
    pf: !Ingress | notice: &Buf >> _,
    ts: !Tabs,
    idx: TabIx,
    step: TabSave,
    all: Toggle,
    run: SaveRun
): TabSaved =
    case+ step of
    | ~TabSaveNothing(image) => @{saved = true, image = image}
    | ~TabSaveWrite(n) => @{
            saved = app_note_write(pf | notice, ts, idx, n, save_run_write(run, all)),
            image = false
        }
    | ~TabSaveCheck(n) => let
            val a = ingress_answer(pf | n)
            val next = (
                case+ run of
                | RunFlush() => tabs_flush_checked(ts, idx, all, a)
                | RunSave() => tabs_save_checked(ts, idx, a)
            ): TabSave
        in
            case+ next of
            | ~TabSaveNothing(image) => @{saved = true, image = image}
            | ~TabSaveWrite(w) => @{
                    saved = app_note_write(pf | notice, ts, idx, w, save_run_write(run, all)),
                    image = false
                }
            | ~TabSaveCheck(again) => let
                    (* a checked save names no second check; one would be a fault of the tab list *)
                    val () = need_free(again)
                    val () =
                        println!("event=tab_save status=rejected reason=second_check index=", idx)
                in
                    @{saved = false, image = false}
                end
        end

(* The physical save of tab idx (the note written, its unsaved copy removed). *)
fun app_tab_save(pf: !Ingress | notice: &Buf >> _, ts: !Tabs, idx: TabIx): TabSaved =
    app_tab_save_run(pf | notice, ts, idx, tabs_save_plan(ts, idx), Off, RunSave)

fun note_edited_at{k,i:nat} .<k>. (
    pf: !Ingress | ts: !TabList(k),
    idx: int(i),
    now: Instant
): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, path, _, _, rest) =>
        if idx = 0 then
            note_edited(pf | doc, path, now)
        else
            note_edited_at(pf | rest, arith_sub(idx, 1), now)

(* Every change of a tab's text goes through here; a negative index names no tab. *)
fun app_tabs_sync(pf: !Ingress | ts: !Tabs, idx: TabIx): void =
    if idx >= 0 then
        note_edited_at(pf | ts, idx, ingress_now(pf | ))
    else
        ()

(* Every freshly loaded tab is looked at once (a restored session, a note just opened): one
   with an unsaved copy has unwritten edits again. *)
fun adopt_from{k:nat} .<k>. (pf: !Ingress | ts: !TabList(k), now: Instant): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, path, _, _, rest) => let
            val () =
                if doc_adopted(doc) then
                    ()
                else
                    note_adopt(pf | doc, path, now)
        in
            adopt_from(pf | rest, now)
        end

fun app_adopt_tabs(pf: !Ingress | ts: !Tabs, now: Instant): void = adopt_from(pf | ts, now)

(* ---- The pause before the write --------------------------------------------------- *)

(* A tab with unwritten edits that has something to write: a path, or the text of an
   untitled tab (it is named first). *)
fun note_writable{n,t:nat}(doc: !DocOf(n, t), path: !Buf): bool =
    doc_unsaved_at(doc) > 0LL andalso (buf_len(path) > 0 orelse doc_text_len(doc) > 0)

(* The earliest time a tab's note is due to be written, 0 when none is. *)
fun autosave_deadline{k:nat} .<k>. (ts: !TabList(k), due: Deadline, delay: Duration): Deadline =
    case+ ts of
    | TNil() => due
    | TCons(doc, path, _, _, rest) => let
            val at = doc_unsaved_at(doc)
            val waits = (
                case+ doc_conflict(doc) of
                | DocInSync() => note_writable(doc, path)
                | DocConflicted() => false
                | DocRemoved() => false
                | DocPostponed() => false
            ): bool
            val next = (
                if not(waits) then
                    due
                else if due = 0LL orelse at + delay < due then
                    at + delay
                else
                    due
            ): Deadline
        in
            autosave_deadline(rest, next, delay)
        end

fun note_due{k,i:nat} .<k>. (ts: !TabList(k), idx: int(i), now: Instant, delay: Duration): bool =
    case+ ts of
    | TNil() => false
    | TCons(doc, path, _, _, rest) =>
        if idx > 0 then
            note_due(rest, arith_sub(idx, 1), now, delay)
        else
            case+ doc_conflict(doc) of
            | DocInSync() => note_writable(doc, path) andalso now >= doc_unsaved_at(doc) + delay
            | DocConflicted() => false
            | DocRemoved() => false
            | DocPostponed() => false

(* A write that failed is tried again after another pause, not every frame. *)
fun note_retry_later{k,i:nat} .<k>. (ts: !TabList(k), idx: int(i), now: Instant): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) =>
        if idx > 0 then
            note_retry_later(rest, arith_sub(idx, 1), now)
        else
            case+ doc_conflict(doc) of
            | DocInSync() =>
                if doc_unsaved_at(doc) > 0LL then
                    doc_set_unsaved(doc, now)
                else
                    ()
            | DocConflicted() => ()
            | DocRemoved() => ()
            | DocPostponed() => ()

(* ---- Untitled tabs are named before they are written ------------------------------ *)

stadef NAME_TRIES_MAX = 1000

macdef UNTITLED_NAME_TRIES = 1000

(* base, mark, " i" past the first, ".md": the i-th file name tried. *)
fun numbered_path(base: !Buf, mark: string, i: Nat, out: &Buf >> _): void = let
    val () = buffer_clear(out)
    val () = buffer_append_all(out, base)
    val () = buffer_append_string(out, mark)
    val () =
        if i > 0 then let
            val () = buffer_append_string(out, " ")
        in
            buffer_append_integer(out, i)
        end else
            ()
in
    buffer_append_string(out, ".md")
end

(* dst (empty) becomes the path without its ".md". *)
fun without_md(path: !Buf, dst: &Buf >> _): void = let
    val n = buf_len(path)
    val () = buffer_append_all(dst, path)
in
    if n < 3 then
        ()
    else if ends(path, ".md") then
        buf_truncate(dst, arith_sub(n, 3))
    else
        ()
end

(* The first name from i on that no file has. *)
fun free_path{k,i:nat | i + k <= NAME_TRIES_MAX} .<k>. (
    pf: !Ingress | left: int(k),
    base: !Buf,
    i: int(i),
    out: &Buf >> _
): bool =
    if left = 0 then
        false
    else let
        val () = numbered_path(base, "", i, out)
    in
        if ingress_exists(pf | buffer_c_string(out)) then
            free_path(pf | left - 1, base, arith_add(i, 1), out)
        else
            true
    end

(* The untitled tab's file: vault/title.md, or the first "title N.md" that is free. *)
fun name_cell{n,t:nat}(
    pf: !Ingress | doc: !DocOf(n, t),
    path: &Buf >> _,
    title: &Buf >> _,
    vault: !Buf,
    blank: bool
): void =
    if buf_len(path) > 0 orelse buf_len(vault) <= 0 then
        ()
    else if not(blank) andalso doc_text_len(doc) = 0 then
        ()
    else let
        var full: Buf = buf_make(256)
        var base: Buf = buf_make(256)
        var out: Buf = buf_make(256)
        val () = child_path(vault, title, full)
        val () = without_md(full, base)
        val () =
            if free_path(pf | UNTITLED_NAME_TRIES, base, 0, out) then let
                val () = buffer_clear(path)
                val () = buffer_append_all(path, out)
                val () = buffer_clear(title)
            in
                base_name_no_md(path, title)
            end else
                note_fault_log(NoteNotNamed(), buffer_c_string(base))
        val () = buf_free(full)
        val () = buf_free(base)
    in
        buf_free(out)
    end

fun name_untitled_at{k,i:nat} .<k>. (
    pf: !Ingress | ts: !TabList(k),
    idx: int(i),
    vault: !Buf,
    blank: bool
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, _, rest) =>
        if idx = 0 then let
            val () = name_cell(pf | doc, path, title, vault, blank)
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = name_untitled_at(pf | rest, arith_sub(idx, 1), vault, blank)
            prval () = fold@(ts)
        in
            ()
        end

(* Names tab idx when it is untitled and holds text (blank: also when it is empty). *)
fun app_name_untitled(pf: !Ingress | ts: !Tabs, idx: TabIx, vault: !Buf, blank: bool): void =
    if idx >= 0 then
        name_untitled_at(pf | ts, idx, vault, blank)
    else
        ()

fun name_untitled_from{n,i:nat | i <= n; n <= TABS_MAX} .<n-i>. (
    pf: !Ingress | ts: !Tabs,
    n: int(n),
    i: int(i),
    vault: !Buf
): void =
    if i >= n then
        ()
    else let
        val () = app_name_untitled(pf | ts, i, vault, false)
    in
        name_untitled_from(pf | ts, n, i + 1, vault)
    end

fun app_name_all_untitled(pf: !Ingress | ts: !Tabs, vault: !Buf): void =
    name_untitled_from(pf | ts, tabs_len(ts), 0, vault)

(* ---- Saving -------------------------------------------------------------------- *)

fun tab_named{k,i:nat} .<k>. (ts: !TabList(k), idx: int(i)): bool =
    case+ ts of
    | TNil() => false
    | TCons(_, path, _, _, rest) =>
        if idx > 0 then
            tab_named(rest, arith_sub(idx, 1))
        else
            buf_len(path) > 0

fun autosave_from{n,i:nat | i <= n; n <= TABS_MAX} .<n-i>. (
    pf: !Ingress | notice: &Buf >> _,
    ts: !Tabs,
    n: int(n),
    i: int(i),
    now: Instant,
    delay: Duration,
    vault: !Buf
): void =
    if i >= n then
        ()
    else let
        val () =
            if note_due(ts, i, now, delay) then let
                val () = app_name_untitled(pf | ts, i, vault, false)
                val r = app_tab_save(pf | notice, ts, i)
            in
                if r.saved andalso tab_named(ts, i) then
                    ()
                else
                    note_retry_later(ts, i, now)
            end else
                ()
    in
        autosave_from(pf | notice, ts, n, i + 1, now, delay, vault)
    end

fun app_autosave(
    pf: !Ingress | notice: &Buf >> _,
    ts: !Tabs,
    now: Instant,
    delay: Duration,
    vault: !Buf
): void = autosave_from(pf | notice, ts, tabs_len(ts), 0, now, delay, vault)

(* Writes every tab with unwritten edits now (before the tree renames, moves, copies or
   deletes: the unsaved copies are named by path). *)
fun save_unsaved_from{n,i:nat | i <= n; n <= TABS_MAX} .<n-i>. (
    pf: !Ingress | notice: &Buf >> _,
    ts: !Tabs,
    n: int(n),
    i: int(i)
): void =
    if i >= n then
        ()
    else let
        val r = app_tab_save(pf | notice, ts, i)
    in
        if r.saved then
            save_unsaved_from(pf | notice, ts, n, i + 1)
        else
            save_unsaved_from(pf | notice, ts, n, i + 1)
    end

fun app_save_unsaved(pf: !Ingress | notice: &Buf >> _, ts: !Tabs): void =
    save_unsaved_from(pf | notice, ts, tabs_len(ts), 0)

(* ---- Nothing is left unwritten -----------------------------------------------------

   Before the tabs leave memory (quitting, leaving the vault) every unwritten edit reaches
   the disk. A note another program changed or removed is never written over: the editor's
   text goes beside it to "name (kaydedilmemiş).md" (its unsaved copy stays, so the merge
   is offered again when the note is next opened). *)

macdef COPY_MARK = " (kaydedilmemiş)"

(* The note at out already holds this text. *)
fun note_holds{n,t:nat}(pf: !Ingress | doc: !DocOf(n, t), out: !Buf): bool =
    case+ note_disk(pf | out) of
    | ~FileBytes(b) => let
            val same = doc_text_equals(doc, b)
            val () = buf_free(b)
        in
            same
        end
    | ~FileMissing() => false
    | ~FileRejected(e) => let
            val () = ingress_reject("note_copy_check", e, "next_copy")
        in
            false
        end

fun write_copy{k,i:nat | i + k <= NAME_TRIES_MAX}{n,t:nat} .<k>. (
    pf: !Ingress | left: int(k),
    doc: !DocOf(n, t),
    base: !Buf,
    i: int(i),
    out: &Buf >> _
): void =
    if left = 0 then
        note_fault_log(NoteNotCopied(), buffer_c_string(base))
    else let
        val () = numbered_path(base, COPY_MARK, i, out)
    in
        if not(ingress_exists(pf | buffer_c_string(out))) then (
            case+ doc_saved(ingress_answer(
                pf | doc_save_need(doc, buffer_c_string(out), WriteNotePhysical())
            )) of
            | ~EffectDone() =>
                println!("event=note_copy status=written path=", buffer_c_string(out))
            | ~EffectFailed(_) => note_fault_log(NoteNotCopied(), buffer_c_string(out))
        ) else if note_holds(pf | doc, out) then
            ()
        else
            write_copy(pf | left - 1, doc, base, arith_add(i, 1), out)
    end

fun copy_unwritten{n,t:nat}(pf: !Ingress | doc: !DocOf(n, t), path: !Buf): void = let
    var base: Buf = buf_make(256)
    var out: Buf = buf_make(256)
    val () = without_md(path, base)
    val () = write_copy(pf | UNTITLED_NAME_TRIES, doc, base, 0, out)
    val () = buf_free(base)
in
    buf_free(out)
end

fun copy_unwritten_at{k,i:nat} .<k>. (pf: !Ingress | ts: !TabList(k), idx: int(i)): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, path, _, _, rest) =>
        if idx > 0 then
            copy_unwritten_at(pf | rest, arith_sub(idx, 1))
        else
            copy_unwritten(pf | doc, path)

fun tab_unwritten{k,i:nat} .<k>. (ts: !TabList(k), idx: int(i)): bool =
    case+ ts of
    | TNil() => false
    | TCons(doc, path, _, _, rest) =>
        if idx > 0 then
            tab_unwritten(rest, arith_sub(idx, 1))
        else
            doc_unsaved_at(doc) > 0LL andalso buf_len(path) > 0

fun save_everything_from{n,i:nat | i <= n; n <= TABS_MAX} .<n-i>. (
    pf: !Ingress | notice: &Buf >> _,
    ts: !Tabs,
    n: int(n),
    i: int(i)
): void =
    if i >= n then
        ()
    else let
        val () =
            if tab_unwritten(ts, i) then let
                val r = app_tab_save(pf | notice, ts, i)
            in
                if r.saved andalso not(tab_unwritten(ts, i)) then
                    ()
                else
                    copy_unwritten_at(pf | ts, i)
            end else
                ()
    in
        save_everything_from(pf | notice, ts, n, i + 1)
    end

fun app_save_everything(pf: !Ingress | notice: &Buf >> _, ts: !Tabs, vault: !Buf): void = let
    val () = app_name_all_untitled(pf | ts, vault)
in
    save_everything_from(pf | notice, ts, tabs_len(ts), 0)
end

(* Tab i leaves the list when its text is saved (tabs_drop_saved), its document's work published. *)
fun app_tab_let_go(ts: Tabs, i: Nat, saved: Toggle): Tabs = let
    var left: PendingWork = pending_work_none()
    val rest = tabs_drop_saved(ts, i, saved, left)
    val () = pending_work_publish(left)
in
    rest
end

(* Closing tab i saves it first; a tab whose save failed stays open. *)
fun app_tabs_drop(pf: !Ingress | notice: &Buf >> _, ts: Tabs, i: Nat): Tabs = let
    val r = app_tab_save(pf | notice, ts, i)
in
    app_tab_let_go(ts, i, toggle_of(r.saved))
end

fun app_tabs_drop_kept(
    pf: !Ingress | notice: &Buf >> _,
    ts: Tabs,
    i: TabIx,
    kept: &ClosedDocs >> _
): Tabs = let
    val r = app_tab_save(pf | notice, ts, i)
    val stamp = (
        case+ tabs_keep_plan(ts, i, r.saved, r.image, kept) of
        | ~None_vt() => None_vt()
        | ~Some_vt(n) => Some_vt(ingress_answer(pf | n))
    ): Option_vt(Answer(nk_stamp))
    var left: PendingWork = pending_work_none()
    val rest = tabs_drop_kept_saved(ts, i, toggle_of(r.saved), kept, stamp, left)
    val () = pending_work_publish(left)
in
    rest
end

fun app_tabs_flush_from{n,i:nat | i <= n; n <= TABS_MAX} .<n-i>. (
    pf: !Ingress | notice: &Buf >> _,
    ts: !Tabs,
    n: int(n),
    i: int(i),
    vault: !Buf,
    all: Toggle
): void =
    if i >= n then
        ()
    else let
        val r =
            app_tab_save_run(pf | notice, ts, i, tabs_flush_plan(ts, i, vault, all), all, RunFlush)
    in
        if r.saved then
            app_tabs_flush_from(pf | notice, ts, n, i + 1, vault, all)
        else
            app_tabs_flush_from(pf | notice, ts, n, i + 1, vault, all)
    end

(* Every tab, its path resolved under the vault first: all writes every one (an explicit
   save), else only those whose file is missing or has an unsaved copy (on exit). *)
fun app_tabs_flush(pf: !Ingress | notice: &Buf >> _, ts: Tabs, vault: !Buf, all: Toggle): Tabs = let
    val () = app_tabs_flush_from(pf | notice, ts, tabs_len(ts), 0, vault, all)
in
    ts
end

fun app_tabs_ensure_paths(pf: !Ingress | notice: &Buf >> _, ts: Tabs, vault: !Buf): Tabs =
    app_tabs_flush(pf | notice, ts, vault, On)

fun app_tabs_flush_paths(pf: !Ingress | notice: &Buf >> _, ts: Tabs, vault: !Buf): Tabs =
    app_tabs_flush(pf | notice, ts, vault, Off)
