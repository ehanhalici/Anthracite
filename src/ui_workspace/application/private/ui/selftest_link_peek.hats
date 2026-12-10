(* A link's note preview in reading mode: the links of a note are found where they are drawn
   (an outside address is none), a rest on one waits the tip delay and then shows its note in a
   box below it, the box stays while the pointer moves onto it and closes when it leaves both;
   a link to a note that is not there shows the small box; in edit mode nothing waits. *)
macdef PEEK_TEST_W = 1000
macdef PEEK_TEST_H = 700

fun selftest_peek_note(pf: !Ingress | root: string, name: string, text: string): void = let
    val path = selftest_fixture_path(root, name)
    var body = buf_make(64)
    val () = buffer_append_string(body, text)
    val written = app_write_text(pf | path, body)
    val () =
        if ieq(written, 1) then
            ()
        else
            println!("event=selftest_fixture status=failed reason=write_failed")
    val () = buf_free(body)
in
    buf_free(path)
end

fun selftest_peek_state(pf: !Ingress | root: string): App_record = let
    val () = selftest_scroll_dir(pf | root, "peek-vault")
    val () = selftest_peek_note(pf | root, "peek-vault/hedef.md", "# Hedef\nhedef notun metni\n")
    val () = selftest_peek_note(
        pf | root,
        "peek-vault/kaynak.md",
        "[[hedef]] ve [[yok]] ve [dis](https://example.com)\n"
    )
    val vault = selftest_fixture_path(root, "peek-vault")
    val source = selftest_fixture_path(root, "peek-vault/kaynak.md")
    val tabs = app_tabs_open(pf | TNil(), source)
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
in
    app_record_make(
        vault,
        tabs,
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
        ViewRead(),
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

fun selftest_peek_frame(pf: !Ingress | a: !App, f: !Font, r: !Rend): void = let
    val () = rend_begin(r, PEEK_TEST_W, PEEK_TEST_H)
in
    app_draw(pf | a, f, r, PEEK_TEST_W, PEEK_TEST_H)
end

(* The first row of the notes: the first y at or below the top of the document. *)
fun selftest_peek_row{y:nat | y <= 700} .<700-y>. (s: &App_record, y: int(y)): Px =
    if y >= 700 then
        0
    else if ige(y, s.doc_top_y) then
        arith_add(y, 8)
    else
        selftest_peek_row(s, arith_add(y, 1))

(* The first x on row y (from x on) where the link to want is found. *)
fun selftest_peek_scan{x:nat | x <= 1000} .<1000-x>. (
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    x: int(x),
    y: Px,
    want: string,
    rel: &Buf >> _,
    anchor: &Buf >> _
): Option_vt(Px) =
    if x >= 1000 then
        None_vt()
    else let
        val @(tab, spot) = link_peek_find(f, r, s, PEEK_TEST_W, x, y, rel, anchor)
        val hit = link_spot_is_note(spot) andalso ieq(c_strcmp(buffer_c_string(rel), want), 0)
    in
        if hit then
            Some_vt(x)
        else
            selftest_peek_scan(f, r, s, arith_add(x, 1), y, want, rel, anchor)
    end

fun selftest_peek_find(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    y: Px,
    want: string
): Option_vt(Px) = let
    var rel: Buf = buf_make(64)
    var anchor: Buf = buf_make(32)
    val found = selftest_peek_scan(f, r, s, 280, y, want, rel, anchor)
    val () = buf_free(rel)
    val () = buf_free(anchor)
    val () = font_set_px(f, s.fontpx)
in
    found
end

(* An outside address is no link to a note: nothing on the row names it. *)
fun selftest_peek_external(f: !Font, r: !Rend, s: &App_record >> _, y: Px): bool =
    case+ selftest_peek_find(f, r, s, y, "https://example.com") of
    | ~Some_vt(_) => false
    | ~None_vt() => true

fun peek_shown_box(s: &App_record): bool = peek_is_shown(s.peek) andalso peek_box_drawn(s.peek)

(* A rest at (x, y): it waits (no frame is due yet); once due a frame shows the box. *)
fun selftest_peek_rest(pf: !Ingress | a: !App, f: !Font, r: !Rend, x: Px, y: Px): bool = let
    val waited =
        case+ a of
        | @APP(s) => let
                val () = s.now := ingress_now(pf | )
                val () = link_peek_motion(s, x, y)
                val waiting = peek_is_waiting(s.peek)
                prval () = fold@(a)
            in
                waiting
            end
    val early = app_work_pending(pf | a)
    val () =
        case+ a of
        | @APP(s) => let
                (* the wait is over *)
                val () = s.peek.due_ns := 1L
            in
                fold@(a)
            end
    val due = app_work_pending(pf | a)
    val () = selftest_peek_frame(pf | a, f, r)
in
    waited andalso not(early) andalso due
end

(* The box below the link stays while the pointer is on it and goes when the pointer leaves. *)
fun selftest_peek_leave(a: !App): @(bool, bool, bool) =
    case+ a of
    | @APP(s) => let
            val box = s.peek.box
            val below = ige(box.y, s.peek.at_y)
            val kept = not(link_peek_moved_off(s, box.x, box.y))
            val () = link_peek_motion(s, box.x, box.y)
            val still = peek_is_shown(s.peek)
            val leaves = link_peek_moved_off(s, 5, 5)
            val () = link_peek_motion(s, 5, 5)
            val closed = not(peek_is_shown(s.peek)) andalso not(peek_is_waiting(s.peek))
            prval () = fold@(a)
        in
            @(below, kept andalso still, leaves andalso closed)
        end

fun selftest_peek_shown(a: !App): bool =
    case+ a of
    | @APP(s) => let
            val shown = peek_shown_box(s)
            prval () = fold@(a)
        in
            shown
        end

(* In edit mode a rest on the link starts no wait. *)
fun selftest_peek_edit(a: !App, x: Px, y: Px): bool =
    case+ a of
    | @APP(s) => let
            val () = s.viewmode := ViewEdit()
            val () = link_peek_motion(s, x, y)
            val idle = not(peek_is_waiting(s.peek)) andalso not(peek_is_shown(s.peek))
            val () = s.viewmode := ViewRead()
            prval () = fold@(a)
        in
            idle
        end

(* Where the links are, on the first row of the drawn note. *)
fun selftest_peek_points(a: !App, f: !Font, r: !Rend): @(Px, Option_vt(Px), Option_vt(Px), bool) =
    case+ a of
    | @APP(s) => let
            val y = selftest_peek_row(s, 0)
            val note = selftest_peek_find(f, r, s, y, "hedef")
            val gone = selftest_peek_find(f, r, s, y, "yok")
            val external = selftest_peek_external(f, r, s, y)
            prval () = fold@(a)
        in
            @(y, note, gone, external)
        end

fun selftest_peek_run(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
    val @(y, note, gone, external) = selftest_peek_points(a, f, r)
    val @(note_ok, below, kept, leaves) = (
        case+ note of
        | ~Some_vt(x) => let
                val rested = selftest_peek_rest(pf | a, f, r, x, y)
                val shown = selftest_peek_shown(a)
                val @(below, kept, leaves) = selftest_peek_leave(a)
            in
                @(rested andalso shown, below, kept, leaves)
            end
        | ~None_vt() => @(false, false, false, false)
    ): @(bool, bool, bool, bool)
    val missing = (
        case+ gone of
        | ~Some_vt(x) => let
                val rested = selftest_peek_rest(pf | a, f, r, x, y)
            in
                rested andalso selftest_peek_shown(a)
            end
        | ~None_vt() => false
    ): bool
    val edit = selftest_peek_edit(a, 400, y)
    val () = println!(
        "event=link_peek note=",
        note_ok,
        " below=",
        below,
        " kept=",
        kept,
        " leaves=",
        leaves,
        " missing=",
        missing,
        " external=",
        external,
        " edit=",
        edit
    )
in
    note_ok andalso below andalso kept andalso leaves andalso missing andalso external andalso edit
end

fun selftest_link_peek(pf: !Ingress | r: !Rend, root: string): int = let
    val state = selftest_peek_state(pf | root)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    var app = APP(state)
    val ok = selftest_peek_run(pf | app, f, r)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    if native andalso ok then 1 else 0
end
