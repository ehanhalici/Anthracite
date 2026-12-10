(* A link's note preview in reading mode: the links of a note are found where they are drawn
   (an outside address is none); a rest on one waits PEEK_DELAY_MS (not the tip delay) and then
   shows its note in a box below it, as wide as the text column (its text laid out at exactly
   the column's width) and as high as the rows chosen; the wheel over the box scrolls the note
   inside it (up to its end and back to its top) and is used up; the box stays while the pointer
   is on it, closes PEEK_DELAY_MS after the pointer left both unless it comes back first, and
   gives its note back; a link to a note that is not there shows the small box; the wheel off
   the box closes it; in edit mode nothing waits. *)
macdef PEEK_TEST_W = 1000
macdef PEEK_TEST_H = 700
macdef PEEK_TEST_COLUMNS = 40
macdef PEEK_TEST_LINES = 10

fun selftest_peek_note(pf: !Ingress | root: string, name: string, body: !Buf): void = let
    val path = selftest_fixture_path(root, name)
    val written = app_write_text(pf | path, body)
    val () =
        if ieq(written, 1) then
            ()
        else
            println!("event=selftest_fixture status=failed reason=write_failed")
in
    buf_free(path)
end

fun selftest_peek_text(pf: !Ingress | root: string, name: string, text: string): void = let
    var body = buf_make(64)
    val () = buffer_append_string(body, text)
    val () = selftest_peek_note(pf | root, name, body)
in
    buf_free(body)
end

(* k numbered lines, so the target note is many boxes tall. *)
fun selftest_peek_lines{k:nat} .<k>. (body: &Buf >> _, k: int(k)): void =
    if k = 0 then
        ()
    else let
        val () = buffer_append_string(body, "hedef satırı\n")
    in
        selftest_peek_lines(body, arith_sub(k, 1))
    end

(* The target: a heading, a paragraph longer than the text column (it wraps), many lines. *)
fun selftest_peek_target(pf: !Ingress | root: string): void = let
    var body = buf_make(4096)
    val () = buffer_append_string(body, "# Hedef\n")
    val () = buffer_append_string(
        body,
        "hedef notun uzun paragrafı metin sütunundan geniştir ve kutunun içinde sarılır; "
    )
    val () = buffer_append_string(
        body,
        "sarma sütunun genişliğinde olur, kutu da o genişlikte açılır.\n"
    )
    val () = selftest_peek_lines(body, 120)
    val () = selftest_peek_note(pf | root, "peek-vault/hedef.md", body)
in
    buf_free(body)
end

fun selftest_peek_state(pf: !Ingress | root: string): App_record = let
    val () = selftest_scroll_dir(pf | root, "peek-vault")
    val () = selftest_peek_target(pf | root)
    val () = selftest_peek_text(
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

(* A narrow text column and a short box: the note's paragraph wraps and the note scrolls. *)
fun selftest_peek_choose(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = s.run := opt_set(s.run, OptWrapColumns, PEEK_TEST_COLUMNS)
            val () = s.run := opt_set(s.run, OptPeekLines, PEEK_TEST_LINES)
        in
            fold@(a)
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
    want: string
): Option_vt(Px) =
    if x >= 1000 then
        None_vt()
    else let
        val @(tab, spot) = link_peek_find(f, r, s, PEEK_TEST_W, x, y)
        val hit =
            link_spot_is_note(spot) andalso ieq(c_strcmp(buffer_c_string(s.peek_rel), want), 0)
    in
        if hit then
            Some_vt(x)
        else
            selftest_peek_scan(f, r, s, arith_add(x, 1), y, want)
    end

fun selftest_peek_find(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    y: Px,
    want: string
): Option_vt(Px) = let
    val found = selftest_peek_scan(f, r, s, 280, y, want)
    val () = font_set_px(f, s.fontpx)
in
    found
end

(* An outside address is no link to a note: nothing on the row names it. *)
fun selftest_peek_external(f: !Font, r: !Rend, s: &App_record >> _, y: Px): bool =
    case+ selftest_peek_find(f, r, s, y, "https://example.com") of
    | ~Some_vt(_) => false
    | ~None_vt() => true

fun peek_shown_box(s: &App_record): bool = peek_is_open(s.peek) andalso peek_box_drawn(s.peek)

(* The wait set now ends PEEK_DELAY_MS later. *)
fun peek_waits_delay(s: &App_record): bool = s.peek.due_ns = due_after(s, PEEK_DELAY_MS)

(* A rest at (x, y): it waits PEEK_DELAY_MS (no frame is due yet); once due a frame shows the
   box. *)
fun selftest_peek_rest(pf: !Ingress | a: !App, f: !Font, r: !Rend, x: Px, y: Px): bool = let
    val waited =
        case+ a of
        | @APP(s) => let
                val () = s.now := ingress_now(pf | )
                val () = link_peek_motion(s, x, y)
                val waiting = peek_is_waiting(s.peek) andalso peek_waits_delay(s)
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
    val () = selftest_peek_frame(pf | a, f, r)
in
    waited andalso not(early) andalso due
end

fun selftest_peek_shown(a: !App): bool =
    case+ a of
    | @APP(s) => let
            val shown = peek_shown_box(s)
            prval () = fold@(a)
        in
            shown
        end

(* The box is below the link, as wide as the text column with the embed's margins, its text laid
   out at exactly the column's width (editor_colw of PEEK_TEST_COLUMNS in the document's face),
   and PEEK_TEST_LINES rows high (the note is taller). *)
fun selftest_peek_size(f: !Font, r: !Rend, a: !App): @(bool, bool, bool) =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.doc_fontpx)
            val lh = font_line_h(f)
            val column = editor_colw(f, r, 0, 100000, PEEK_TEST_COLUMNS)
            val () = font_set_px(f, s.fontpx)
            val box = s.peek.box
            val below = ige(box.y, s.peek.at_y)
            val laid = link_peek_laid_width(s.peek_note)
            val wraps = ieq(laid, column) andalso ieq(arith_sub(box.w, column), arith_add(lh, 16))
            val rows = ieq(box.h, arith_add(arith_mul(PEEK_TEST_LINES, lh), 16))
            val () = println!(
                "event=link_peek_size column=",
                column,
                " laid=",
                laid,
                " box_w=",
                box.w,
                " box_h=",
                box.h,
                " lh=",
                lh
            )
            prval () = fold@(a)
        in
            @(below, wraps, rows)
        end

fun selftest_peek_notch(btn: Btn, x: Px, y: Px): Pointer =
    @{btn = btn, x = x, y = y, mods = @{ctrl = false, shift = false, alt = false}}

fun selftest_peek_box_point(a: !App): @(Px, Px) =
    case+ a of
    | @APP(s) => let
            val box = s.peek.box
            prval () = fold@(a)
        in
            @(box.x, box.y)
        end

fun selftest_peek_scrolled(a: !App): Nat =
    case+ a of
    | @APP(s) => let
            val scrolled = link_peek_scrolled(s.peek_note)
            prval () = fold@(a)
        in
            scrolled
        end

fun selftest_peek_step(a: !App): Nat =
    case+ a of
    | @APP(s) => let
            val step = s.run.wheel_px
            prval () = fold@(a)
        in
            step
        end

(* k notches over the box, a frame after each; true when every one was used up. *)
fun selftest_peek_notches{k:nat} .<k>. (
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    b: Pointer,
    k: int(k)
): bool =
    if k = 0 then
        true
    else let
        val used = app_link_peek_wheel(a, b)
        val () = selftest_peek_frame(pf | a, f, r)
    in
        used andalso selftest_peek_notches(pf | a, f, r, b, arith_sub(k, 1))
    end

(* The wheel over the box moves the note in it a wheel step and is used up; it stops at the
   note's end and at its top; the box stays open. *)
fun selftest_peek_wheel(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val @(x, y) = selftest_peek_box_point(a)
    val step = selftest_peek_step(a)
    val down = selftest_peek_notch(BtnWheelDown, x, y)
    val used = selftest_peek_notches(pf | a, f, r, down, 1)
    val one = selftest_peek_scrolled(a)
    val many = selftest_peek_notches(pf | a, f, r, down, 100)
    val far = selftest_peek_scrolled(a)
    val more = selftest_peek_notches(pf | a, f, r, down, 2)
    val held = selftest_peek_scrolled(a)
    val up = selftest_peek_notch(BtnWheelUp, x, y)
    val lifted = selftest_peek_notches(pf | a, f, r, up, 1)
    val back = selftest_peek_scrolled(a)
    val open = selftest_peek_shown(a)
    val () = println!(
        "event=link_peek_wheel used=",
        used,
        " one=",
        one,
        " far=",
        far,
        " held=",
        held,
        " back=",
        back
    )
in
    used
        andalso many
        andalso more
        andalso lifted
        andalso ieq(one, step)
        andalso igt(far, step)
        andalso ieq(held, far)
        andalso ieq(arith_sub(far, back), step)
        andalso open
end

(* The pointer moves onto the box (it stays shown), off both (it closes PEEK_DELAY_MS later and
   is still drawn until then), back onto the box (the closing stops), off again; once the time
   is up a frame closes it and its note goes back. *)
fun selftest_peek_leave(pf: !Ingress | a: !App, f: !Font, r: !Rend): @(bool, bool, bool) = let
    val @(bx, by) = selftest_peek_box_point(a)
    val kept =
        case+ a of
        | @APP(s) => let
                val () = s.now := ingress_now(pf | )
                val () = link_peek_motion(s, bx, by)
                val kept = peek_shown_box(s) andalso not(peek_is_timed(s.peek))
                val () = link_peek_motion(s, 5, 5)
                val closing = peek_is_open(s.peek) andalso peek_is_timed(s.peek)
                val timed = peek_waits_delay(s)
                prval () = fold@(a)
            in
                kept andalso closing andalso timed
            end
    (* before the time the box is still drawn *)
    val () = selftest_peek_frame(pf | a, f, r)
    val still = selftest_peek_shown(a)
    val back =
        case+ a of
        | @APP(s) => let
                val () = link_peek_motion(s, bx, by)
                val back = peek_shown_box(s) andalso not(peek_is_timed(s.peek))
                val () = link_peek_motion(s, 5, 5)
                (* the time is up *)
                val () = s.peek.due_ns := 1L
                prval () = fold@(a)
            in
                back
            end
    val due = app_work_pending(pf | a)
    val () = selftest_peek_frame(pf | a, f, r)
    val closed =
        case+ a of
        | @APP(s) => let
                val closed =
                    not(peek_is_open(s.peek))
                        andalso not(peek_is_waiting(s.peek))
                        andalso ieq(link_peek_laid_width(s.peek_note), 0)
                prval () = fold@(a)
            in
                closed
            end
in
    @(kept, still andalso back, due andalso closed)
end

(* The wheel off the box closes it and goes on to the page. *)
fun selftest_peek_wheel_off(a: !App): bool = let
    val off = selftest_peek_notch(BtnWheelDown, 5, 5)
    val used = app_link_peek_wheel(a, off)
in
    not(used) andalso not(selftest_peek_shown(a))
end

(* In edit mode a rest on the link starts no wait. *)
fun selftest_peek_edit(a: !App, x: Px, y: Px): bool =
    case+ a of
    | @APP(s) => let
            val () = s.viewmode := ViewEdit()
            val () = link_peek_motion(s, x, y)
            val idle = not(peek_is_waiting(s.peek)) andalso not(peek_is_open(s.peek))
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

typedef PeekChecks = @{
    note = bool,
    below = bool,
    wraps = bool,
    rows = bool,
    wheel = bool,
    kept = bool,
    still = bool,
    closed = bool
}

fun peek_checks_none(): PeekChecks =
    @{
        note = false,
        below = false,
        wraps = false,
        rows = false,
        wheel = false,
        kept = false,
        still = false,
        closed = false
    }

fun peek_checks_ok(c: PeekChecks): bool =
    c.note
        andalso c.below
        andalso c.wraps
        andalso c.rows
        andalso c.wheel
        andalso c.kept
        andalso c.still
        andalso c.closed

(* The link to the note there: shown after the rest, its size, its wheel, its closing. *)
fun selftest_peek_target_link(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px
): PeekChecks = let
    val rested = selftest_peek_rest(pf | a, f, r, x, y)
    val shown = selftest_peek_shown(a)
    val @(below, wraps, rows) = selftest_peek_size(f, r, a)
    val wheel = selftest_peek_wheel(pf | a, f, r)
    val @(kept, still, closed) = selftest_peek_leave(pf | a, f, r)
in
    @{
        note = rested andalso shown,
        below = below,
        wraps = wraps,
        rows = rows,
        wheel = wheel,
        kept = kept,
        still = still,
        closed = closed
    }
end

fun selftest_peek_run(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_peek_choose(a)
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
    val @(y, note, gone, external) = selftest_peek_points(a, f, r)
    val checks = (
        case+ note of
        | ~Some_vt(x) => selftest_peek_target_link(pf | a, f, r, x, y)
        | ~None_vt() => peek_checks_none()
    ): PeekChecks
    val @(missing, wheel_off) = (
        case+ gone of
        | ~Some_vt(x) => let
                val rested = selftest_peek_rest(pf | a, f, r, x, y)
                val missing = rested andalso selftest_peek_shown(a)
            in
                @(missing, selftest_peek_wheel_off(a))
            end
        | ~None_vt() => @(false, false)
    ): @(bool, bool)
    val edit = selftest_peek_edit(a, 400, y)
    val () = println!(
        "event=link_peek note=",
        checks.note,
        " below=",
        checks.below,
        " wraps=",
        checks.wraps,
        " rows=",
        checks.rows,
        " wheel=",
        checks.wheel,
        " kept=",
        checks.kept,
        " still=",
        checks.still,
        " closed=",
        checks.closed,
        " missing=",
        missing,
        " wheel_off=",
        wheel_off,
        " external=",
        external,
        " edit=",
        edit
    )
in
    peek_checks_ok(checks) andalso missing andalso wheel_off andalso external andalso edit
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
