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
   document for the new file; an image tab reads no note. *)
fun app_open_note_at(pf: !Ingress | notice: &Buf >> _, ts: Tabs, idx: TabIx, path: Buf): Tabs =
    if app_is_image(pf | path) then
        app_tabs_open_at(pf | ts, idx, path)
    else
        case+ ingress_answer(pf | NeedNote(need_path_of(path))) of
        | ~AnswerNote(r) =>
            case+ r of
            | ~NoteRejected(e) => let
                    val () = ingress_reject("note", e, note_fallback(e))
                    val () = notice_put(notice, note_refused_text(e), path)
                    val () = buf_free(path)
                in
                    ts
                end
            | ~NoteRead(note) => app_tabs_open_note(ts, idx, path, NoteRead(note))
            | ~NoteMissing() => app_tabs_open_note(ts, idx, path, NoteMissing())

fun app_open_note(pf: !Ingress | notice: &Buf >> _, ts: Tabs, path: Buf): Tabs =
    app_open_note_at(pf | notice, ts, ~1, path)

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
    if effect_took(ingress_write_file(pf | buf_cstr(path), body)) then
        1
    else
        0

(* Self-test of the door as the application uses it: a note that is not valid UTF-8 opens
   no tab, sets the notice line and is left on disk byte for byte (1 when all hold). *)
fun selftest_invalid_note(pf: !Ingress | root: string): [r:nat | r <= 1] int(r) = let
    val path = selftest_fixture_path(root, "invalid-utf8.md")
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
    val () = tabs_free(ts)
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
    val removed = effect_took(ingress_unlink(pf | buf_cstr(path)))
    val () = buf_free(path)
    val ok = wrote = 1 andalso no_tab andalso shown andalso kept andalso removed
    val () = println!("event=app_selftest_note invalid_note=", (if ok then 1 else 0): int)
in
    if ok then 1 else 0
end
