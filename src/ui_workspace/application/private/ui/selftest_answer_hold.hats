(* The frames keep the renderer's answers until a watcher tells of a change
   (frame_answers): an embedded note changed on disk is seen once the vault watcher was
   read, its unsaved copy once the copies watcher was, and while a watcher cannot tell,
   every frame asks. The height of the layout tells which text the embed was laid out
   from. *)
fun selftest_hold_lines{n:nat} .<n>. (body: &Buf >> _, left: int(n)): void =
    if left = 0 then
        ()
    else let
        val () = buffer_append_string(body, "satir\n\n")
    in
        selftest_hold_lines(body, left - 1)
    end

fun selftest_hold_write{n:nat}(pf: !Ingress | root: string, lines: int(n)): void = let
    val path = selftest_fixture_path(root, "hold-vault/kid.md")
    var body = buf_make(256)
    val () = selftest_hold_lines(body, lines)
    val _ = app_write_text(pf | path, body)
    val () = buf_free(body)
in
    buf_free(path)
end

fun selftest_hold_state(pf: !Ingress | root: string): App_record = let
    val () = selftest_scroll_dir(pf | root, "hold-vault")
    val () = selftest_hold_write(pf | root, 2)
    val vault = selftest_fixture_path(root, "hold-vault")
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
in
    app_record_make(
        vault,
        TNil(),
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        18,
        18,
        ViewEdit(),
        false,
        0,
        0,
        true,
        280,
        0,
        km,
        ClosedNone(),
        ingress_now(pf | )
    )
end

(* The layout of a frame after frame_answers: no refresh of its own, only the answers to
   what it asks. *)
fun selftest_hold_layout{nD1,tD1:nat}{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    f: !Font,
    d: !DocOf(nD1, tD1),
    s: &App_record >> _,
    r: !Rend
): int = let
    val height = prepare_document_layout(f, d, s.cache, r, s.vault, 18, 720, ViewRead)
in
    if left = 0 then
        height
    else if render_settle(pf | s.cache) then
        selftest_hold_layout(pf | left - 1, f, d, s, r)
    else
        height
end

(* One frame: its answers, then the layout drawn with them. *)
fun selftest_hold_frame{nD1,tD1:nat}(
    pf: !Ingress | f: !Font,
    d: !DocOf(nD1, tD1),
    s: &App_record >> _,
    r: !Rend
): int = let
    val () = frame_answers(pf | s)
in
    selftest_hold_layout(pf | 16, f, d, s, r)
end

(* The watchers a running application has, in place of the state's empty ones. *)
fun selftest_hold_watch(pf: !Ingress | s: &App_record >> _): void = let
    val old = s.watch
    val () = s.watch := ingress_watch_open(pf | )
    val () = ingress_watch_close(old)
    val () = app_watch_vault(pf | s)
    val old_copies = s.copies
    val () = s.copies := ingress_watch_open(pf | )
    val () = ingress_watch_close(old_copies)
in
    ingress_watch_copies(pf | s.copies)
end

fun selftest_hold_lost_root(pf: !Ingress | root: string): bool = let
    val path = selftest_fixture_path(root, "hold-gone")
    val made = ingress_mkdir(pf | buffer_c_string(path))
    var w: Watcher = ingress_watch_open(pf | )
    val () = ingress_watch_tree(pf | w, path)
    val before = ingress_watch_complete(w)
    val removed = ingress_rmdir(pf | buffer_c_string(path))
    val+ ~WatchReadOf(xs, _, _) = ingress_watch_poll(pf | w)
    val () = changes_free(xs)
    val after = ingress_watch_complete(w)
    val () = ingress_watch_close(w)
    val () = buf_free(path)
in
    made andalso before andalso removed andalso not(after)
end

(* The vault is watched no more: a watcher that cannot tell. *)
fun selftest_hold_unwatch(s: &App_record >> _): void = let
    val old = s.watch
    val () = s.watch := WatcherOf(~1, buf_make(1), buf_make(1), 0, 0)
in
    ingress_watch_close(old)
end

(* Writes the unsaved copy of kid.md, or (physical) saves it, which also removes the copy:
   the text a doc of n lines holds. *)
fun selftest_hold_copy{n:nat}(pf: !Ingress | root: string, lines: int(n), to: WriteTo): bool = let
    val path = selftest_fixture_path(root, "hold-vault/kid.md")
    var body = buf_make(256)
    val () = selftest_hold_lines(body, lines)
    var doc: Doc = doc_open()
    val () = doc_insert(doc, buf_ptr(body), buf_len(body))
    val ok = doc_saved(ingress_answer(pf | doc_save_need(doc, buffer_c_string(path), to)))
    val () = doc_free(doc)
    val () = buf_free(body)
    val () = buf_free(path)
in
    ok
end

(* k rounds of lay out and answer, stopping with the last answers not yet used. *)
fun selftest_hold_rounds{nD1,tD1:nat}{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    f: !Font,
    d: !DocOf(nD1, tD1),
    s: &App_record >> _,
    r: !Rend
): void =
    if left = 0 then
        ()
    else let
        (* why: a round only drives the loads; the height is checked by the frames after it *)
        val _ = prepare_document_layout(f, d, s.cache, r, s.vault, 18, 720, ViewRead)
        (* why: every round settles once; whether it asked again is not what the test counts *)
        val _ = render_settle(pf | s.cache)
    in
        selftest_hold_rounds(pf | left - 1, f, d, s, r)
    end

fun selftest_hold_fresh(s: &App_record >> _): void = let
    val () = cache_free(s.cache)
    val () = s.cache := CNil()
in
    s.answers_stale := true
end

(* A load cut after k rounds may leave the note's text answered but unused (a frame out of
   work budget does that). A change after it must not let that old text be used: the layout
   then is the layout a fresh cache makes. *)
fun selftest_hold_cut{nD1,tD1:nat}{n:nat} .<n>. (
    pf: !Ingress | rounds: int(n),
    f: !Font,
    d: !DocOf(nD1, tD1),
    s: &App_record >> _,
    r: !Rend,
    root: string,
    sound: bool
): bool =
    if rounds = 0 then
        sound
    else let
        val () = selftest_hold_write(pf | root, 2)
        (* why: the test draws its own frames; the redraw hint is not needed *)
        val _ = watch_poll(pf | s)
        val () = selftest_hold_fresh(s)
        val () = frame_answers(pf | s)
        val () = selftest_hold_rounds(pf | rounds, f, d, s, r)
        val () = selftest_hold_write(pf | root, 12)
        (* why: the test draws its own frames; the redraw hint is not needed *)
        val _ = watch_poll(pf | s)
        val after = selftest_hold_frame(pf | f, d, s, r)
        val () = selftest_hold_fresh(s)
        val clean = selftest_hold_frame(pf | f, d, s, r)
        val ok = ieq(after, clean)
        val () =
            if ok then
                ()
            else
                println!(
                    "event=answer_hold_cut rounds=",
                    rounds,
                    " after=",
                    after,
                    " clean=",
                    clean
                )
    in
        selftest_hold_cut(pf | rounds - 1, f, d, s, r, root, sound andalso ok)
    end

fun selftest_answer_hold(pf: !Ingress | r: !Rend, root: string): int = let
    var s: App_record = selftest_hold_state(pf | root)
    val () = selftest_hold_watch(pf | s)
    val watched = ingress_watch_complete(s.watch) andalso ingress_watch_complete(s.copies)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 18)
    val () = rend_begin(r, 800, 600)
    var doc: Doc = doc_open()
    val text = "![[kid]]\n\nson\n"
    val () = doc_insert(doc, c_str_ptr(text), c_strlen(text))
    (* what making the fixture changed is read first *)
    val _ = watch_poll(pf | s)
    val first = selftest_hold_frame(pf | f, doc, s, r)
    val entries = render_memo_count(s.cache)
    val () = selftest_hold_write(pf | root, 12)
    val held = selftest_hold_frame(pf | f, doc, s, r)
    val told = watch_poll(pf | s)
    val changed = selftest_hold_frame(pf | f, doc, s, r)
    val wrote = selftest_hold_copy(pf | root, 22, WriteNoteShadow())
    val copy_told = watch_poll(pf | s)
    (* a changed copy asks its own entries again; the vault's answers are not stale *)
    val only_copy = not(s.answers_stale)
    val copied = selftest_hold_frame(pf | f, doc, s, r)
    (* saving removes the copy again *)
    val saved = selftest_hold_copy(pf | root, 22, WriteNotePhysical())
    (* why: the test draws its own frames; the redraw hint is not needed *)
    val _ = watch_poll(pf | s)
    val after_save = selftest_hold_frame(pf | f, doc, s, r)
    val cut = selftest_hold_cut(pf | 8, f, doc, s, r, root, true)
    (* the cuts left kid.md at 12 lines: back to the 22 the next check starts from *)
    val () = selftest_hold_write(pf | root, 22)
    (* why: the test draws its own frames; the redraw hint is not needed *)
    val _ = watch_poll(pf | s)
    val _ = selftest_hold_frame(pf | f, doc, s, r)
    (* the watched root goes away: the watcher can tell no more *)
    val lost_root = selftest_hold_lost_root(pf | root)
    val () = selftest_hold_unwatch(s)
    val () = selftest_hold_write(pf | root, 32)
    val unwatched = selftest_hold_frame(pf | f, doc, s, r)
    val () = println!(
        "event=answer_hold watched=",
        watched,
        " entries=",
        entries,
        " first=",
        first,
        " held=",
        held,
        " changed=",
        changed,
        " copied=",
        copied,
        " saved=",
        after_save,
        " unwatched=",
        unwatched
    )
    val () = doc_free(doc)
    val () = font_free(f)
    val () = selftest_search_release(s)
in
    if native
        andalso watched
        andalso igt(entries, 0)
        andalso ieq(held, first)
        andalso told
        andalso igt(changed, held)
        andalso wrote
        andalso copy_told
        andalso only_copy
        andalso igt(copied, changed)
        andalso saved
        andalso ieq(after_save, copied)
        andalso cut
        andalso lost_root
        andalso igt(unwatched, after_save)
    then
        1
    else
        0
end
