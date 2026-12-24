(* ---- The merge window's input, and the changes other programs make ---------------- *)

(* The disk text of path (empty when it is not there). *)
fun merge_disk_text(pf: !Ingress | path: !Buf): Buf =
    case+ note_disk(pf | path) of
    | ~FileBytes(b) => b
    | ~FileMissing() => buf_make(1)
    | ~FileRejected(e) => let
            val () = ingress_reject("merge_read", e, "empty")
        in
            buf_make(1)
        end

(* The document of a conflicted tab, asked again from the disk: 0 none needed, 1 the window
   opened. A note back to its base, or to the editor's text, needs no merge. *)
fun merge_open_for{n,t:nat}(
    pf: !Ingress | s: &App_record >> _,
    doc: !DocOf(n, t),
    path: !Buf
): bool = let
    val theirs = merge_disk_text(pf | path)
in
    if doc_base_equals(doc, theirs) then let
        val () = buf_free(theirs)
        val () = doc_set_conflict(doc, DocInSync)
    in
        false
    end else if doc_text_equals(doc, theirs) then let
        val () = doc_set_conflict(doc, DocInSync)
        val need = doc_save_need(doc, buffer_c_string(path), WriteNotePhysical())
        val ok = note_replace_now(pf | doc, need, NoteWasBytes(theirs))
        val () =
            if ok then
                ()
            else
                note_fault_log(NoteNotSaved(), buffer_c_string(path))
    in
        false
    end else let
        var base: Buf = buf_make(1)
        val () = doc_base_copy(doc, base)
        var ours: Buf = buf_make(1)
        val () = doc_text(doc, ours)
        val () = merge_open_window(s, path, base, ours, theirs)
    in
        true
    end
end

fun merge_scan{k:nat} .<k>. (pf: !Ingress | s: &App_record >> _, ts: !TabList(k)): bool =
    case+ ts of
    | TNil() => false
    | TCons(doc, path, _, _, rest) =>
        case+ doc_conflict(doc) of
        | DocConflicted() =>
            if merge_open_for(pf | s, doc, path) then
                true
            else
                merge_scan(pf | s, rest)
        | DocInSync() => merge_scan(pf | s, rest)
        | DocRemoved() => merge_scan(pf | s, rest)
        | DocPostponed() => merge_scan(pf | s, rest)

(* Opens the window for the first tab in conflict, when it is not open. *)
fun app_merge_sync(pf: !Ingress | s: &App_record >> _): void =
    if merge_is_open(s) then
        ()
    else let
        val ts = s.tabs
        val () = s.tabs := TNil()
        (* why: a window the scan opened is held in s.merge, which the next frame draws *)
        val _ = merge_scan(pf | s, ts)
        val ph = s.tabs
        val () = s.tabs := ts
    in
        pending_work_publish(tabs_free(ph))
    end

(* The result replaces the editor's text as an edit (undo brings the old one back). *)
fun merge_set_text(d: &Doc >> Doc, result: !Buf): void = let
    val caret = doc_caret(d)
    val () = doc_set_caret_move(d, 0)
    val len = doc_text_len(d)
    val () = doc_set_caret_extend(d, len)
    val n = buf_len(result)
    val () =
        if n > 0 then
            doc_insert_buf(d, result)
        else
            doc_delete(d)
in
    doc_set_caret_move(d, caret)
end

fun merge_apply_doc(pf: !Ingress | doc: &Doc >> Doc, path: !Buf, result: !Buf): void = let
    val () = merge_set_text(doc, result)
    (* the note on disk is the new base: the write below replaces exactly it *)
    val () = doc_set_base(doc, merge_disk_text(pf | path))
    val () = doc_set_conflict(doc, DocInSync)
    val () = doc_set_unsaved(doc, ingress_now(pf | ))
in
    note_edited(pf | doc, path, ingress_now(pf | ))
end

fun merge_apply_at{k,i:nat} .<k>. (
    pf: !Ingress | ts: &TabList(k) >> TabList(k),
    idx: int(i),
    result: !Buf
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, _, _, rest) =>
        if idx = 0 then let
            val () = merge_apply_doc(pf | doc, path, result)
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = doc_touch(doc)
            val () = merge_apply_at(pf | rest, arith_sub(idx, 1), result)
            prval () = fold@(ts)
        in
            ()
        end

fun merge_apply_tabs(pf: !Ingress | ts: Tabs, idx: TabIx, result: !Buf): Tabs =
    if idx < 0 then
        ts
    else let
        var cells = ts
        val () = merge_apply_at(pf | cells, idx, result)
    in
        cells
    end

fun merge_tab_postpone{k,i:nat} .<k>. (ts: !TabList(k), idx: int(i)): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) =>
        if idx = 0 then
            doc_set_conflict(doc, DocPostponed)
        else
            merge_tab_postpone(rest, arith_sub(idx, 1))

(* The path and the result of a decided merge; the window closes. *)
datavtype MergeDone =
      MergeNotReady of ()
    | MergeReady of (Buf, Buf)

fun merge_take_result(s: &App_record >> _): MergeDone = let
    val done = (
        case+ s.merge of
        | MergeClosed() => MergeNotReady()
        | @MergeShown(p, m, _, _, _, _) => let
                val r = (
                    if merge_pending(m) <= 0 then let
                        var result: Buf = buf_make(256)
                        val () = merge_result(m, result)
                    in
                        MergeReady(buffer_clone(p), result)
                    end else
                        MergeNotReady()
                ): MergeDone
                prval () = fold@(s.merge)
            in
                r
            end
    ): MergeDone
    val () =
        case+ done of
          MergeReady(_, _) => merge_close(s)
        | MergeNotReady() => ()
in
    done
end

fun merge_write(pf: !Ingress | s: &App_record >> _, path: !Buf, result: !Buf): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val idx = tabs_find_path(ts, path)
    val merged = (
        if idx >= 0 then
            merge_apply_tabs(pf | ts, idx, result)
        else
            ts
    ): Tabs
    val () =
        if idx >= 0 then let
            val r = app_tab_save(pf | merged, idx)
        in
            if r.saved then
                ()
            else
                println!("event=merge status=failed reason=not_written")
        end else
            ()
    val ph = s.tabs
    val () = s.tabs := merged
    val () = pending_work_publish(tabs_free(ph))
    val () = s.treedirty := On
in
    s.search_catalog := CatalogStale
end

fun merge_confirm(pf: !Ingress | s: &App_record >> _): void =
    case+ merge_take_result(s) of
    | ~MergeNotReady() => ()
    | ~MergeReady(path, result) => let
            val () = merge_write(pf | s, path, result)
            val () = buf_free(path)
        in
            buf_free(result)
        end

fun merge_postpone(s: &App_record >> _): void = let
    var path: Buf = buf_make(128)
    val () = (
        case+ s.merge of
        | MergeClosed() => ()
        | @MergeShown(p, _, _, _, _, _) => let
                val () = buffer_append_all(path, p)
                prval () = fold@(s.merge)
            in
            end
    )
    val idx = tabs_find_path(s.tabs, path)
    val () =
        if idx >= 0 then
            merge_tab_postpone(s.tabs, idx)
        else
            ()
    val () = buffer_clear(s.notice)
    val () = buffer_append_string(
        s.notice,
        "Fark ertelendi, not kaydedilmiyor. Ctrl+S ile yeniden açılır."
    )
    val () = buf_free(path)
in
    merge_close(s)
end

(* A choice changes heights: the layout is made again. *)
fun merge_decide(s: &App_record >> _, c: Nat, side: MergeSide, take: bool): void =
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(_, m, _, _, width, _) => let
            val () = merge_choose(m, c, side, toggle_of(take))
            val () = width := ~1
            prval () = fold@(s.merge)
        in
        end

fun merge_apply_clean(s: &App_record >> _): void =
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(_, m, _, _, width, _) => let
            val () = merge_take_clean(m)
            val () = width := ~1
            prval () = fold@(s.merge)
        in
        end

fun merge_scroll_by(s: &App_record >> _, delta: Px): void =
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(_, _, scroll, _, _, _) => let
            (* clamp: scrolling above the top stops there; the drawing bounds the end *)
            val () = scroll := max(0, docpx_offset(llint_of_int(scroll) + llint_of_int(delta), 0LL))
            prval () = fold@(s.merge)
        in
        end

(* The change button at (x, y): its chunk, side and whether it takes; c = ~1 when none. *)
typedef MergeHit = @{
    chunk = [c:int | ~1 <= c; c <= MERGE_CHUNKS] int(c),
    side = MergeSide,
    take = bool
}

fun merge_side_hit(
    g: MergeGeo,
    kind: ChunkKind,
    c: [c:nat | c <= MERGE_CHUNKS] int(c),
    side: MergeSide,
    y0: WindowY,
    x: Px,
    y: Px
): MergeHit = let
    val none = @{chunk = ~1, side = MergeBase, take = false}: MergeHit
in
    if not(merge_has_side(kind, side)) then
        none
    else if in_rect(x, y, merge_take_x(g, side), y0, g.choice, g.choice) then
        @{chunk = c, side = side, take = true}
    else if in_rect(x, y, merge_reject_x(g, side), y0, g.choice, g.choice) then
        @{chunk = c, side = side, take = false}
    else
        none
end

fun merge_hit_chunks{k,c,n:nat | k + c <= n; n <= MERGE_CHUNKS}{l:addr} .<k>. (
    left: int(k),
    g: MergeGeo,
    m: !Merge >> _,
    rows: !arrayptr(ChunkPlace, l, n),
    c: int(c),
    scroll: WindowH,
    x: Px,
    y: Px
): MergeHit =
    if left = 0 then
        @{chunk = ~1, side = MergeBase, take = false}
    else let
        val place = arrayptr_get_at_gint<ChunkPlace>(rows, c)
        val top = docpx_window(merge_chunk_y(g, place, scroll), llint_of_int(MERGE_BLOCK_PAD), 0LL)
        val k = merge_chunk(m, c)
        val a = merge_side_hit(g, k.kind, c, MergeOurs, top, x, y)
        val b = merge_side_hit(g, k.kind, c, MergeTheirs, top, x, y)
    in
        if a.chunk >= 0 then
            a
        else if b.chunk >= 0 then
            b
        else
            merge_hit_chunks(left - 1, g, m, rows, arith_add(c, 1), scroll, x, y)
    end

fun merge_hit(g: MergeGeo, s: &App_record >> _, x: Px, y: Px): MergeHit =
    case+ s.merge of
    | MergeClosed() => @{chunk = ~1, side = MergeBase, take = false}
    | @MergeShown(_, m, scroll, rows, _, _) => let
            val inside = y >= g.body_y andalso y < arith_add(g.body_y, g.body_h)
            val none = @{chunk = ~1, side = MergeBase, take = false}: MergeHit
            val hit = (
                if not(inside) then
                    none
                else let
                    val+ MergePlaces(places, n) = rows
                in
                    merge_hit_chunks(n, g, m, places, 0, scroll, x, y)
                end
            ): MergeHit
            prval () = fold@(s.merge)
        in
            hit
        end

(* A press on the body's right edge: on the thumb nothing moves; beside it the thumb comes to the
   pointer, as a press on a bar's track. *)
fun merge_track_press(g: MergeGeo, s: &App_record >> _, y: DragPos): void =
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(_, _, scroll, _, _, total) => let
            val extent = llint_of_int(total)
            val track = @{
                top = g.body_y,
                track_h = g.body_h,
                total = extent,
                vis = g.body_h
            }: [t:nat | t <= WINDOW_Y_MAX] ScrollTrack(t)
            val p = scrollbar_press(track, llint_of_int(scroll), y)
            val next = (
                case+ p.hit of
                | ScrollOnThumb() => scroll
                | ScrollOffThumb() => list_drag(track, y, p.grab)
            ): WindowH
            val () = scroll := next
            prval () = fold@(s.merge)
        in
        end

fun merge_press(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxPos,
    h: PxPos
): void = let
    val () = font_set_px(f, merge_font_px(s, w))
    val g = merge_geo(f, r, w, h, s.run.merge_context)
    val hit = merge_hit(g, s, x, y)
    val hit_chunk = hit.chunk
in
    if hit_chunk >= 0 then
        merge_decide(s, hit_chunk, hit.side, hit.take)
    else if in_rect(x, y, g.apply_x, arith_add(g.my, MERGE_HEADER_Y), g.apply_w, g.btn_h) then
        merge_apply_clean(s)
    else if in_rect(x, y, g.later_x, g.foot_y, g.later_w, g.btn_h) then
        merge_postpone(s)
    else if in_rect(x, y, g.ok_x, g.foot_y, g.ok_w, g.btn_h) then
        merge_confirm(pf | s)
    else if in_rect(
        x,
        y,
        arith_sub(arith_add(g.mx, g.dw), MERGE_BAR_W),
        g.body_y,
        MERGE_BAR_W,
        g.body_h
    )
    then
        merge_track_press(g, s, y)
    else
        ();
    (* events read before the next frame measure with the document's size again *)
    font_set_px(f, s.doc_fontpx)
end

fun merge_key(pf: !Ingress | s: &App_record >> _, k: !KeyPress): void =
    if key_press_is(k, KeyEscape) then
        merge_postpone(s)
    else if key_press_is(k, KeyReturn) then
        merge_confirm(pf | s)
    else
        ()

(* ---- Changes made by other programs ------------------------------------------------ *)

fun path_changed{n:nat} .<n>. (xs: !Changes(n), path: !Buf): bool =
    case+ xs of
    | ChangesNil() => false
    | ChangesCons(p, rest) =>
        if cstr_same(buffer_c_string(p), buffer_c_string(path)) then
            true
        else
            path_changed(rest, path)

fun external_notice(notice: &Buf >> _, message: string, path: !Buf): void = let
    var name: Buf = buf_make(128)
    val () = base_name(path, name)
    val () = notice_put(notice, message, name)
in
    buf_free(name)
end

(* A note without unwritten edits is read again; the caret stays where it was. *)
fun external_reload(pf: !Ingress | doc: &Doc >> Doc, path: !Buf, notice: &Buf >> _): void =
    case+ ingress_read_note(pf | buffer_c_string(path)) of
    | ~NoteRead(note) => let
            val caret = doc_caret(doc)
            val () = doc_load_note(doc, buffer_c_string(path), note)
            val () = doc_loaded_log(buffer_c_string(path))
            val () = doc_mark_saved(doc)
        in
            doc_set_caret_move(doc, caret)
        end
    | ~NoteMissing() => ()
    | ~NoteRejected(e) => let
            val () = ingress_reject("note", e, "kept_old_text")
        in
            external_notice(notice, "Dışarıdaki değişiklik okunamadı: ", path)
        end

(* The disk changed under one tab: reload, nothing, or a conflict for the merge. *)
fun external_tab(pf: !Ingress | doc: &Doc >> Doc, path: !Buf, notice: &Buf >> _): void =
    if not(note_has_path(pf | path)) then
        ()
    else let
        val () = note_adopt(pf | doc, path, ingress_now(pf | ))
    in
        case+ note_disk(pf | path) of
        | ~FileMissing() => let
                val () = (
                    case+ doc_conflict(doc) of
                    | DocRemoved() => ()
                    | DocInSync() => external_notice(
                            notice,
                            "Not dışarıda silindi (Ctrl+S yeniden oluşturur): ",
                            path
                        )
                    | DocConflicted() => ()
                    | DocPostponed() => ()
                )
            in
                doc_set_conflict(doc, DocRemoved)
            end
        | ~FileRejected(e) => let
                val () = ingress_reject("note", e, "kept_old_text")
            in
                external_notice(notice, "Dışarıdaki değişiklik okunamadı: ", path)
            end
        | ~FileBytes(b) => let
                val same = doc_text_equals(doc, b)
                val based = doc_base_equals(doc, b)
                val clean = doc_unsaved_at(doc) = 0LL
            in
                if same andalso not(clean) then let
                    val need = doc_save_need(doc, buffer_c_string(path), WriteNotePhysical())
                    val ok = note_replace_now(pf | doc, need, NoteWasBytes(b))
                in
                    if ok then
                        ()
                    else
                        note_fault_log(NoteNotSaved(), buffer_c_string(path))
                end else let
                    val () = buf_free(b)
                in
                    if same then
                        doc_mark_saved(doc)
                    else if clean then
                        external_reload(pf | doc, path, notice)
                    else if based then
                        doc_set_conflict(doc, DocInSync)
                    else
                        doc_set_conflict(doc, DocConflicted)
                end
            end
    end

(* A tab whose note changed outside is told so; the others forget their last answer. *)
fun external_tab_if(
    pf: !Ingress | doc: &Doc >> Doc,
    path: !Buf,
    notice: &Buf >> _,
    changed: Toggle
): void =
    case+ changed of
    | On() => external_tab(pf | doc, path, notice)
    | Off() => doc_forget(doc)

fun external_tabs{k,n:nat} .<k>. (
    pf: !Ingress | ts: &TabList(k) >> TabList(k),
    xs: !Changes(n),
    lost: bool,
    notice: &Buf >> _
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, _, _, rest) => let
            val changed = lost orelse path_changed(xs, path)
            val () = external_tab_if(pf | doc, path, notice, toggle_of(changed))
            val () = external_tabs(pf | rest, xs, lost, notice)
            prval () = fold@(ts)
        in
            ()
        end

(* A merge shown for a note that changed again is asked afresh. *)
fun merge_refresh{n:nat}(s: &App_record >> _, xs: !Changes(n)): void = let
    val stale = (
        case+ s.merge of
        | MergeClosed() => false
        | @MergeShown(p, _, _, _, _, _) => let
                val hit = path_changed(xs, p)
                prval () = fold@(s.merge)
            in
                hit
            end
    ): bool
in
    if stale then merge_close(s) else ()
end

fun external_tab_list{n:nat}(
    pf: !Ingress | ts: Tabs,
    xs: !Changes(n),
    lost: bool,
    notice: &Buf >> _
): Tabs = let
    var cells = ts
    val () = external_tabs(pf | cells, xs, lost, notice)
in
    cells
end

fun external_apply{n:nat}(
    pf: !Ingress | s: &App_record >> _,
    xs: !Changes(n),
    lost: bool
): void = let
    val () = s.treedirty := On
    val () = s.search_catalog := CatalogStale
    val () = s.answers_stale := true
    val ts = s.tabs
    val () = s.tabs := TNil()
    val next = external_tab_list(pf | ts, xs, lost, s.notice)
    val ph = s.tabs
    val () = s.tabs := next
    val () = pending_work_publish(tabs_free(ph))
in
    merge_refresh(s, xs)
end

(* ---- The changes this program made ------------------------------------------------

   A save is told by the watcher as any change is. The document of the note holds the stamp of the file
   the save wrote and the number of changes it made (note_replace_now): that many changes of the path
   are ours, while the note still has that stamp. Every other change is another program's, and one
   the kernel told together with ours is seen by the stamp. *)
datavtype OwnHolder =
    (* no tab shows the note *)
    | HolderNone of ()
    (* a tab without a stamp, or more than one tab: the others hold the text of before *)
    | HolderUntold of ()
    | HolderTold of (FileStamp)

fun stamp_let_go(stamp: Option_vt(FileStamp)): void =
    case+ stamp of
    | ~Some_vt(_) => ()
    | ~None_vt() => ()

fun own_holder_with(before: OwnHolder, mine: Option_vt(FileStamp)): OwnHolder =
    case+ before of
    | ~HolderNone() => (
            case+ mine of
            | ~Some_vt(stamp) => HolderTold(stamp)
            | ~None_vt() => HolderUntold()
        )
    | ~HolderUntold() => let
            val () = stamp_let_go(mine)
        in
            HolderUntold()
        end
    | ~HolderTold(_) => let
            val () = stamp_let_go(mine)
        in
            HolderUntold()
        end

(* The stamps the tabs of path hold, taken. *)
fun own_holder{k:nat} .<k>. (ts: !TabList(k), path: !Buf, found: OwnHolder): OwnHolder =
    case+ ts of
    | TNil() => found
    | TCons(doc, p, _, _, rest) =>
        if cstr_same(buffer_c_string(p), buffer_c_string(path)) then
            own_holder(rest, path, own_holder_with(found, doc_own_write_take(doc)))
        else
            own_holder(rest, path, found)

fun own_write_take(s: &App_record >> _, path: !Buf): Option_vt(FileStamp) =
    case+ own_holder(s.tabs, path, HolderNone()) of
    | ~HolderNone() => closed_docs_own_write_take(s.closed, path)
    | ~HolderUntold() => None_vt()
    | ~HolderTold(stamp) => Some_vt(stamp)

(* Whether a change of path is a save of this program. *)
fun is_own_change(pf: !Ingress | s: &App_record >> _, path: !Buf): bool =
    case+ own_write_take(s, path) of
    | ~None_vt() => false
    | ~Some_vt(held) =>
        case+ answer_stamp(ingress_answer(pf | NeedStamp(need_path_of(path)))) of
        | ~Some_vt(now) => file_stamp_same(held, now)
        | ~None_vt() => false

(* The changes of xs that other programs made, before those of acc (t in all). A document kept for a
   note another program changed is let go. *)
fun foreign_changes{n,k:nat} .<n>. (
    pf: !Ingress | s: &App_record >> _,
    xs: Changes(n),
    acc: Changes(k),
    t: int(n + k)
): [m:nat | m <= n + k] @(Changes(m), int(m)) =
    case+ xs of
    | ~ChangesNil() => @(acc, t)
    | ~ChangesCons(path, rest) =>
        if is_own_change(pf | s, path) then let
            val () = buf_free(path)
        in
            foreign_changes(pf | s, rest, acc, t - 1)
        end else let
            val () = pending_work_publish(closed_docs_forget(s.closed, path))
        in
            foreign_changes(pf | s, rest, ChangesCons(path, acc), t)
        end

(* Changes were dropped: no stamp tells ours from the others' any more, and no kept document is
   known to be its note. *)
fun own_writes_forget(s: &App_record >> _): void = let
    fun walk{k:nat} .<k>. (ts: !TabList(k)): void =
        case+ ts of
        | TNil() => ()
        | TCons(doc, _, _, _, rest) => let
                val () = doc_own_write_forget(doc)
            in
                walk(rest)
            end

    val () = walk(s.tabs)
in
    pending_work_publish(closed_docs_trim(s.closed, 0, 0))
end

(* A save of this program was told. The tabs, the tree and the search have it already (the search
   reads a note when it looks into it), except a tree ordered by the time of change. The removal of
   the unsaved copy asks the answers that read the note again; a note that had none is asked with
   the rest. *)
fun own_apply(s: &App_record >> _, copy_told: Toggle): void = let
    val () =
        case+ tree_sort_stamp(s.tree_sort) of
        | StampModified() => s.treedirty := On
        | StampCreated() => ()
        | StampNone() => ()
in
    case+ copy_told of
    | On() => ()
    | Off() => s.answers_stale := true
end

(* What the watchers saw since the last poll. Another program's change in the vault goes to the tabs
   and the tree, and the next frame asks the renderer's answers again; a changed unsaved copy
   asks again only what read that note. true when what is shown may differ. *)
fun watch_poll(pf: !Ingress | s: &App_record >> _): bool = let
    val+ ~WatchReadOf(told, n, lost) = ingress_watch_poll(pf | s.watch)
    val () = if lost then own_writes_forget(s) else ()
    val @(xs, others) = foreign_changes(pf | s, told, ChangesNil(), n)
    val () =
        if others > 0 orelse lost then
            external_apply(pf | s, xs, lost)
        else
            ()
    val () = changes_free(xs)
    val+ ~WatchReadOf(copies, m, copies_lost) = ingress_watch_poll(pf | s.copies)
    val () =
        if others < n then
            own_apply(s, toggle_of(m > 0))
        else
            ()
    val changed = n > 0 orelse lost
    val asked = (
        if m > 0 orelse copies_lost then
            render_copies_changed(pf | s.cache, copies, copies_lost)
        else
            0
    ): Nat
    val () = changes_free(copies)
in
    changed orelse asked > 0
end

implement app_external_poll(pf | a) =
    case+ a of
    | @APP(s) => let
            val changed = watch_poll(pf | s)
            val () = fold@(a)
        in
            changed
        end

implement app_watch_wake(a) =
    case+ a of
    | @APP(s) => let
            val wake = ingress_watch_wake(s.watch)
            val () = fold@(a)
        in
            wake
        end

(* The watched tree follows the vault. *)
fun app_watch_vault(pf: !Ingress | s: &App_record >> _): void = let
    val () = ingress_watch_tree(pf | s.watch, s.vault)
in
    s.answers_stale := true
end
