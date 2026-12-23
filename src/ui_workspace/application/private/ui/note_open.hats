(* Notes opened by the shell come through the ingress door (ingress_read_note): their
   bytes reach a document only as a NoteText, valid UTF-8. A note that is refused is not
   opened and its file is left as it is; the refusal is logged once (ingress_reject) and
   shown in the notice line until the next key or click. *)

macdef NOTICE_X = 16
macdef NOTICE_H = 30
macdef NOTICE_MAX_W = 760

(* The notice line becomes the message and the name it is about. *)
fun notice_put(notice: &Buf >> _, message: string, name: !Buf): void = let
    val () = buffer_clear(notice)
    val () = buffer_append_string(notice, message)
in
    buffer_append_all(notice, name)
end

fun note_refused_text(e: IngressError): string =
    case+ e of
    | IngressBadUtf8() => "Not açılmadı: geçerli UTF-8 değil, dosya değiştirilmedi: "
    | IngressTooLarge() => "Not açılmadı: dosya çok büyük: "
    | IngressIoFailed() => "Not açılmadı: dosya okunamadı: "
    | IngressMissing() => "Not açılmadı: dosya yok: "
    | IngressOutOfRange() => "Not açılmadı: dosya okunamadı: "
    | IngressMalformed() => "Not açılmadı: dosya okunamadı: "

(* The link led to no note, and the vault could not be searched to its end (LinkUntold): no empty
   note is opened in the place of one that may be there. *)
fun notice_link_untold(notice: &Buf >> _, link: !Buf): void =
    notice_put(notice, "Not açılmadı: kasa tam okunamadı: ", link)

fun note_fallback(e: IngressError): string =
    case+ e of
    | IngressBadUtf8() => "note_invalid_utf8"
    | IngressTooLarge() => "note_not_opened"
    | IngressIoFailed() => "note_not_opened"
    | IngressMissing() => "note_not_opened"
    | IngressOutOfRange() => "note_not_opened"
    | IngressMalformed() => "note_not_opened"

(* A tab opened through the door (tab_effects.hats). A note that is refused is not opened: the
   refusal is logged once and shown in the notice line; a missing note opens an empty
   document for the new file; an image tab reads no note. A tab named by idx is taken over: its
   note is saved before (app_tab_leave), and its document goes to the store. *)
fun app_open_note_at(
    pf: !Ingress | notice: &Buf >> _,
    ts: Tabs,
    idx: TabIx,
    path: Buf,
    kept: &ClosedDocs >> _
): TabPlaced =
    case+ app_tab_reach(pf | ts, idx, path, kept) of
    | ~TabReachedEnd(r) => r
    | ~TabReachedNote(ts2, path2, r) =>
        case+ r of
        | ~NoteRejected(e) => let
                val () = ingress_reject("note", e, note_fallback(e))
                val () = notice_put(notice, note_refused_text(e), path2)
                val () = buf_free(path2)
            in
                TabKept(ts2)
            end
        | ~NoteRead(note) =>
            app_tab_placed_kept(pf | tabs_put_note(ts2, idx, path2, NoteRead(note)), kept)
        | ~NoteMissing() =>
            app_tab_placed_kept(pf | tabs_put_note(ts2, idx, path2, NoteMissing()), kept)

(* The same without a store. *)
fun app_open_note_alone(
    pf: !Ingress | notice: &Buf >> _,
    ts: Tabs,
    idx: TabIx,
    path: Buf
): TabPlaced = let
    var none = closed_docs_make(Off)
    val r = app_open_note_at(pf | notice, ts, idx, path, none)
    val () = pending_work_publish(closed_docs_free(none))
in
    r
end

fun app_open_note(pf: !Ingress | notice: &Buf >> _, ts: Tabs, path: Buf): Tabs =
    tab_placed_list(app_open_note_alone(pf | notice, ts, ~1, path))

(* The note at path in the place of tab idx's (app_tab_leave comes first). The store of the closed
   documents takes part only while the watcher tells of every change: the stamp of a note changed
   unseen would name the text its tab still held. *)
fun app_open_over(pf: !Ingress | s: &App_record >> _, ts: Tabs, idx: TabIx, path: Buf): TabPlaced =
    if ingress_watch_complete(s.watch) then let
        val placed = app_open_note_at(pf | s.notice, ts, idx, path, s.closed)
        val () = trim_closed(s)
    in
        placed
    end else
        app_open_note_alone(pf | s.notice, ts, idx, path)

(* ---- Another note takes the tab of an open one ---------------------------------------

   As when a tab is closed, its note is saved first and a note that could not be saved keeps its
   tab. The notice line then says why the other note was not opened. *)
datatype TabLeave =
    | LeaveDone
    | LeaveConflict
    | LeaveRemoved
    | LeaveUnwritten

fun leave_after_save{n,t:nat}(doc: !DocOf(n, t), path: !Buf, r: TabSaved): TabLeave =
    if r.saved andalso not(note_writable(doc, path)) then
        LeaveDone
    else
        case+ doc_conflict(doc) of
        | DocInSync() => LeaveUnwritten
        | DocConflicted() => LeaveConflict
        | DocPostponed() => LeaveConflict
        | DocRemoved() => LeaveRemoved

fun leave_at{k,i:nat} .<k>. (ts: !TabList(k), idx: int(i), r: TabSaved): TabLeave =
    case+ ts of
    | TNil() => LeaveDone
    | TCons(doc, path, _, _, rest) =>
        if idx = 0 then
            leave_after_save(doc, path, r)
        else
            leave_at(rest, arith_sub(idx, 1), r)

(* What keeps the open note in its tab, told with its title. *)
fun notice_stays(notice: &Buf >> _, ts: !Tabs, idx: TabIx, message: string): void = let
    var title: Buf = buf_make(64)
    val () = tabs_get_title(ts, idx, title)
    val () = notice_put(notice, message, title)
in
    buf_free(title)
end

(* Whether tab idx may take another note: true once nothing of it is left unwritten (an untitled tab
   with text gets its file first). *)
fun app_tab_leave(pf: !Ingress | notice: &Buf >> _, ts: !Tabs, idx: TabIx, vault: !Buf): bool =
    if idx >= 0 then let
        val () = app_name_untitled(pf | ts, idx, vault, false)
        val r = app_tab_save(pf | ts, idx)
    in
        case+ leave_at(ts, idx, r) of
        | LeaveDone() => true
        | LeaveConflict() => let
                val () = notice_stays(
                    notice,
                    ts,
                    idx,
                    "Not açılmadı: açık notta çözülmemiş çakışma var: "
                )
            in
                false
            end
        | LeaveRemoved() => let
                val () = notice_stays(
                    notice,
                    ts,
                    idx,
                    "Not açılmadı: açık not dışarıda silindi (Ctrl+S yeniden oluşturur): "
                )
            in
                false
            end
        | LeaveUnwritten() => let
                val () = notice_stays(notice, ts, idx, "Not açılmadı: açık not kaydedilemedi: ")
            in
                false
            end
    end else
        true

fun notice_clear(notice: &Buf >> _): void =
    if buf_len(notice) > 0 then
        buffer_clear(notice)
    else
        ()

fun app_notice_clear(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = notice_clear(s.notice)
        in
            fold@(a)
        end

fun ui_draw_notice(f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void =
    case+ a of
    | @APP(s) => let
            val () =
                if buf_len(s.notice) > 0 then let
                    val bw = min(NOTICE_MAX_W, arith_sub(w, arith_mul(NOTICE_X, 2)))
                    val y = arith_sub(h, arith_add(NOTICE_H, NOTICE_X))
                    val () = ui_pane_begin(r, NOTICE_X, y, bw, NOTICE_H, col_danger_soft())
                in
                    draw_s(
                        f,
                        r,
                        arith_add(NOTICE_X, 10),
                        arith_add(y, 7),
                        buffer_c_string(s.notice),
                        col_text()
                    )
                end else
                    ()
        in
            fold@(a)
        end

(* Shell self-test fixtures are written through the door too: 1 when path holds body. *)
fun app_write_text(pf: !Ingress | path: !Buf, body: !Buf): [r:nat | r <= 1] int(r) =
    if ingress_told("selftest", ingress_write_file(pf | buf_cstr(path), body)) then
        1
    else
        0

(* Self-test of the door as the application uses it: a note that is not valid UTF-8 opens
   no tab, sets the notice line and is left on disk byte for byte (1 when all hold). *)
fun selftest_invalid_note(pf: !Ingress | root: string): [r:nat | r <= 1] int(r) = let
    val path = need_path_in(root, "invalid-utf8.md")
    var body = buf_make(8)
    val () = buf_push(body, 97)
    val () = buf_push(body, 255)
    val () = buf_push(body, 10)
    val wrote = app_write_text(pf | path, body)
    val () = buf_free(body)
    var notice = buf_make(0)
    val ts = app_open_note(pf | notice, TNil(), buffer_clone(path))
    val no_tab = tabs_len(ts) = 0
    val shown = buf_len(notice) > 0
    val () = pending_work_publish(tabs_free(ts))
    val () = buf_free(notice)
    val kept = (
        case+ ingress_read_file(pf | buf_cstr(path), 64) of
        | ~FileBytes(b) => let
                val same = buf_len(b) = 3 andalso buf_byte_is(b, 1, 255)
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
    val removed = ingress_told("selftest", ingress_unlink(pf | buf_cstr(path)))
    val () = buf_free(path)
    val ok = wrote = 1 andalso no_tab andalso shown andalso kept andalso removed
    val () = println!("event=app_selftest_note invalid_note=", (if ok then 1 else 0): int)
in
    if ok then 1 else 0
end
