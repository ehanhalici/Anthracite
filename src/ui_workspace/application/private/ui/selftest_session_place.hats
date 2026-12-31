(* A note of long lines in a narrow window, scrolled into its middle and opened again from the session: it starts at the line it was
   left at. Its lines above that one are not laid out yet then, so the pixels alone would name a later line. *)
macdef PLACE_TEST_W = 400
macdef PLACE_TEST_H = 600
macdef PLACE_TEST_Y = 5000LL

fun selftest_place_text{k:nat | k <= 300} .<k>. (left: int(k), text: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = buffer_append_string(
            text,
            "bu satir dar pencerede birkac kez sarilacak kadar uzun yazildi ve hep ayni kaliyor\n"
        )
    in
        selftest_place_text(left - 1, text)
    end

fun selftest_place_drawn(pf: !Ingress | s: App_record, f: !Font, r: !Rend): App_record = let
    var app = APP(s)
    val () = rend_begin(r, PLACE_TEST_W, PLACE_TEST_H)
    val () = app_draw(pf | app, f, r, PLACE_TEST_W, PLACE_TEST_H)
    val+ ~APP(back) = app
in
    back
end

(* Frames until the workers have laid out every line of the note: they hand their rows over only to a frame. *)
fun selftest_place_settled{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    s: App_record,
    f: !Font,
    r: !Rend
): App_record = let
    val drawn = selftest_place_drawn(pf | s, f, r)
in
    if left = 0 then
        drawn
    else if wrap_outstanding() = 0 then
        drawn
    else let
        val () = ingress_pause(pf | SELFTEST_SEARCH_FRAME_MICROSECONDS)
    in
        selftest_place_settled(pf | left - 1, drawn, f, r)
    end
end

fun selftest_place_seen(s: &App_record): DocPlace =
    case+ s.tabs of
    | TNil() => @{line = 0, within = 0LL}
    | TCons(doc, _, _, sc, _) => doc_place_of(doc, sc)

(* The tabs as a program started now has them. *)
fun selftest_place_reopened(pf: !Ingress | s: &App_record >> _, root: string): void = let
    var panes = buf_make(8)
    val () = buf_push(panes, 0)
    val () = config_save_session(
        pf | root,
        @{
            font_px = 18,
            doc_font_px = 18,
            viewmode = ViewEdit(),
            split = Off(),
            active = 0,
            righti = 0,
            side_open = Off(),
            sidew = 260
        },
        panes,
        s.open_dirs,
        s.tabs
    )
    val old = s.tabs
    val () = s.tabs := TNil()
    val () = pending_work_publish(tabs_free(old))
    var dirs = buf_make(8)
    val @(tabs, _, _, _, _, _, _, _, _) =
        restore_session(pf | config_load_session(pf | root), panes, dirs)
    val none = s.tabs
    val () = s.tabs := tabs
    val () = pending_work_publish(tabs_free(none))
    val () = buf_free(panes)
in
    buf_free(dirs)
end

datatype PlaceKey =
    | PlaceWord
    | PlaceNewline

fun selftest_place_put(pf: !Ingress | ts: Tabs, key: PlaceKey, scratch: &Buf >> _): Tabs =
    case+ key of
    | PlaceWord() => tabs_ins(ts, 0, c_str_ptr("satir"), 5)
    | PlaceNewline() => apply_key_newline(pf | ts, 0, scratch)

(* What was written, and the frame that shows it. *)
fun selftest_place_key(
    pf: !Ingress | s: App_record,
    f: !Font,
    r: !Rend,
    key: PlaceKey
): App_record = let
    var s0: App_record = s
    val ts = s0.tabs
    val () = s0.tabs := TNil()
    val ts = selftest_place_put(pf | ts, key, s0.scratch)
    val none = s0.tabs
    val () = s0.tabs := ts
    val () = pending_work_publish(tabs_free(none))
in
    selftest_place_drawn(pf | s0, f, r)
end

(* Whether the view stays at the top while so many lines are written in a note that began empty. *)
fun selftest_place_writes{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    s: App_record,
    f: !Font,
    r: !Rend,
    stays: bool
): @(App_record, bool) =
    if left = 0 then
        @(s, stays)
    else let
        val s1 = selftest_place_key(pf | s, f, r, PlaceWord())
        var s2: App_record = selftest_place_key(pf | s1, f, r, PlaceNewline())
        val top = tabs_get_scroll(s2.tabs, 0)
    in
        selftest_place_writes(pf | left - 1, s2, f, r, stays andalso top = 0LL)
    end

(* Lines written one after the other at the end of a short note: all of them stay in view. *)
fun selftest_place_written(pf: !Ingress | r: !Rend, root: string): bool = let
    val path = need_path_in(root, "place-vault/kisa.md")
    var text = buf_make(8)
    val wrote = app_write_text(pf | path, text)
    val () = buf_free(text)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    val tabs = app_tabs_open(pf | TNil(), path)
    var s0: App_record = selftest_app_make(pf | need_path_in(root, "place-vault"), tabs, ViewEdit())
    val () = s0.side := SideNone
    var s1: App_record = selftest_place_drawn(pf | s0, f, r)
    val @(s2, stays) = selftest_place_writes(pf | 5, s1, f, r, true)
    var s3: App_record = s2
    val () = font_close(f, r)
    val () = selftest_search_release(s3)
    val () = println!("event=written_place stays=", stays)
in
    native andalso wrote = 1 andalso stays
end

fun selftest_session_place(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    val () = selftest_scroll_dir(pf | root, "place-vault")
    val path = need_path_in(root, "place-vault/uzun.md")
    var text = buf_make(1024)
    val () = selftest_place_text(300, text)
    val wrote = app_write_text(pf | path, text)
    val () = buf_free(text)
    val vault = need_path_in(root, "place-vault")
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    val tabs = app_tabs_open(pf | TNil(), path)
    var s0: App_record = selftest_app_make(pf | vault, tabs, ViewEdit())
    val () = s0.side := SideNone
    var s1: App_record = selftest_place_drawn(pf | s0, f, r)
    val ts = s1.tabs
    val () = s1.tabs := tabs_set_scroll(ts, 0, PLACE_TEST_Y)
    var s2: App_record = selftest_place_drawn(pf | s1, f, r)
    val left = selftest_place_seen(s2)
    val () = selftest_place_reopened(pf | s2, root)
    (* a session written before the first frame keeps the place too *)
    val kept = selftest_place_seen(s2)
    val () = selftest_place_reopened(pf | s2, root)
    var s3: App_record = selftest_place_drawn(pf | s2, f, r)
    val again = selftest_place_seen(s3)
    var s4: App_record = selftest_place_settled(pf | 1000, s3, f, r)
    val settled = selftest_place_seen(s4)
    val () = font_close(f, r)
    val () = selftest_search_release(s4)
    val stays = selftest_place_written(pf | r, root)
    val () = println!(
        "event=session_place left=",
        left.line,
        " kept=",
        kept.line,
        " again=",
        again.line,
        " settled=",
        settled.line
    )
in
    if native
        andalso wrote = 1
        andalso left.line > 5
        andalso kept.line = left.line
        andalso again.line = left.line
        andalso again.within = left.within
        andalso settled.line = left.line
        andalso stays
    then
        1
    else
        0
end
