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
macdef PEEK_TEST_COLUMNS = 50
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
    (* a link the box follows (PEEK_LINK_AT) *)
    val () = buffer_append_string(body, "[[ucuncu]] baglanti\n")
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
    val () = selftest_peek_text(pf | root, "peek-vault/ucuncu.md", "üçüncü not\n")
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
            val () = s.run := opt_set(s.run, OptPeekColumns, PEEK_TEST_COLUMNS)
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

(* The document's line height in the face at its current size: the rows the reading view lays
   the note out in (a tab's too); 0 for one higher than a pixel coordinate, which no face here
   has. *)
fun peek_test_row_h(f: !Font): PxNat = let
    val row = font_pane_document_line_px(f, font_line_h(f))
in
    if row <= PX_MAX_VALUE then row else 0
end

(* The box is below the link, as wide as the text column with the embed's margins, its text laid
   out at exactly the column's width (editor_colw of PEEK_TEST_COLUMNS in the document's face),
   and PEEK_TEST_LINES rows of the document's line height high (the note is taller). *)
fun selftest_peek_size(f: !Font, r: !Rend, a: !App): @(bool, bool, bool) =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.doc_fontpx)
            val lh = font_line_h(f)
            val row = peek_test_row_h(f)
            val column = editor_colw(f, r, 0, 100000, PEEK_TEST_COLUMNS)
            val () = font_set_px(f, s.fontpx)
            val box = s.peek.box
            val below = ige(box.y, s.peek.at_y)
            val laid = link_peek_laid_width(s.peek_note)
            val wraps = ieq(laid, column) andalso ieq(arith_sub(box.w, column), arith_add(lh, 16))
            val rows = ieq(box.h, arith_add(arith_mul(PEEK_TEST_LINES, row), 16))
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
                lh,
                " row=",
                row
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

(* ---- Selecting in the box, copying, following its link ------------------------------- *)

(* Offsets of the target note: "notun" in its paragraph ("# Hedef\n" is 8 bytes, the link line
   "[[ucuncu]] baglanti\n" 20, then "hedef "), and a byte inside the link's text. *)
macdef PEEK_WORD_AT = 34
macdef PEEK_WORD_END = 39
macdef PEEK_LINK_AT = 12

(* v as a window coordinate: the first y from y on that equals it (0 when none up to 1000). *)
fun selftest_peek_px{y:nat | y <= 1000} .<1000-y>. (v: int, y: int(y)): [p:nat | p <= 1000] int(p) =
    if y >= 1000 then
        0
    else if ieq(y, v) then
        y
    else
        selftest_peek_px(v, arith_add(y, 1))

(* The window point inside the glyph that starts at offset at of the held note, in the box drawn
   last (its text at the box's left plus the embed's inset, below the box's pad of 8, scrolled
   as the box is). *)
fun peek_point_of(f: !Font, a: !App, at: int): @(Px, Px) =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.doc_fontpx)
            val box = s.peek.box
            var scratch: Buf = buf_make(256)
            val p = (
                case+ s.peek_note of
                | PeekNoteHeld(child, _, _, laid) => visual_offset_point(
                        f,
                        child,
                        at,
                        embed_text_x(f, box.x),
                        arith_add(box.y, 8),
                        laid.scroll,
                        scratch
                    )
                | PeekNoteImage(_, _, _, _) => @{x = 0, y = 0}
                | PeekNoteNone() => @{x = 0, y = 0}
                | PeekNoteMissing() => @{x = 0, y = 0}
            ): VisualPoint
            val () = buf_free(scratch)
            val () = font_set_px(f, s.fontpx)
            prval () = fold@(a)
        in
            @(arith_add(selftest_peek_px(p.x, 0), 2), arith_add(selftest_peek_px(p.y, 0), 6))
        end

fun peek_mods(ctrl: bool, shift: bool): Mods = @{ctrl = ctrl, shift = shift, alt = false}

fun peek_take_is(t: PeekTake, want: PeekTake): bool =
    case+ t of
    | PeekPassed() => (
            case+ want of
            | PeekPassed() => true
            | PeekTaken() => false
            | PeekCopied() => false
        )
    | PeekTaken() => (
            case+ want of
            | PeekTaken() => true
            | PeekPassed() => false
            | PeekCopied() => false
        )
    | PeekCopied() => (
            case+ want of
            | PeekCopied() => true
            | PeekPassed() => false
            | PeekTaken() => false
        )

(* The event as app_event hands it to the box first; it is freed as a taken event is. *)
fun selftest_peek_event(pf: !Ingress | a: !App, f: !Font, ev: Event): PeekTake = let
    val take = app_link_peek_take(pf | a, f, ev)
    val () = ingress_event_free(ev)
in
    take
end

fun selftest_peek_button(pf: !Ingress | a: !App, f: !Font, press: Press, x: Px, y: Px): PeekTake =
    selftest_peek_event(
        pf | a,
        f,
        EvButton(press, @{btn = BtnLeft, x = x, y = y, mods = peek_mods(false, false)})
    )

(* A left press and its release at (x, y): both taken by the box. *)
fun selftest_peek_click(pf: !Ingress | a: !App, f: !Font, x: Px, y: Px): bool = let
    val down = selftest_peek_button(pf | a, f, Pressed, x, y)
    val up = selftest_peek_button(pf | a, f, Released, x, y)
in
    peek_take_is(down, PeekTaken) andalso peek_take_is(up, PeekTaken)
end

fun selftest_peek_copy_key(pf: !Ingress | a: !App, f: !Font): PeekTake =
    selftest_peek_event(pf | a, f, EvKey(KeyPressOf(99, Some_vt(99), peek_mods(true, false))))

fun selftest_peek_clip_is(a: !App, want: string): bool =
    case+ a of
    | @APP(s) => let
            val same = ieq(c_strcmp(buffer_c_string(s.clip), want), 0)
            val () = println!("event=link_peek_copy clip=", buffer_c_string(s.clip), " want=", want)
            prval () = fold@(a)
        in
            same
        end

fun selftest_peek_selected(a: !App): bool =
    case+ a of
    | @APP(s) => let
            val selected = link_peek_selected(s.peek_note)
            prval () = fold@(a)
        in
            selected
        end

(* Tab 0 shows the note whose path ends with tail. *)
fun selftest_peek_tab_is(a: !App, tail: string): bool =
    case+ a of
    | @APP(s) => let
            var path = buf_make(64)
            val () = tabs_get_path(s.tabs, 0, path)
            val same = ends(path, tail)
            val () = buf_free(path)
            prval () = fold@(a)
        in
            same
        end

typedef PeekSelectChecks = @{
    press = bool,
    outside = bool,
    drag = bool,
    copy = bool,
    word = bool,
    escape = bool,
    follow = bool
}

(* A press in the box is taken and keeps it, a press outside is not taken; a drag from the
   start to the end of "notun" selects it and the copy key copies it; a second press there
   within the double-click time selects the word; Escape closes the box. *)
fun selftest_peek_select_word(
    pf: !Ingress | a: !App,
    f: !Font
): @(bool, bool, bool, bool, bool, bool) = let
    val @(ax, ay) = peek_point_of(f, a, PEEK_WORD_AT)
    val @(bx, by) = peek_point_of(f, a, PEEK_WORD_END)
    val down = selftest_peek_button(pf | a, f, Pressed, ax, ay)
    val kept = selftest_peek_shown(a)
    val outside = selftest_peek_button(pf | a, f, Pressed, 5, 5)
    val moved =
        selftest_peek_event(pf | a, f, EvMotion(@{x = bx, y = by, mods = peek_mods(false, false)}))
    val up = selftest_peek_button(pf | a, f, Released, bx, by)
    val selected = selftest_peek_selected(a) andalso selftest_peek_shown(a)
    val copied = selftest_peek_copy_key(pf | a, f)
    val clip = selftest_peek_clip_is(a, "notun")
    (* the clip buffer is emptied so the word's copy is seen *)
    val () =
        case+ a of
        | @APP(s) => let
                val () = buffer_clear(s.clip)
            in
                fold@(a)
            end
    val double = selftest_peek_click(pf | a, f, ax, ay)
    val word_copied = selftest_peek_copy_key(pf | a, f)
    val word = selftest_peek_clip_is(a, "notun")
    val escape = selftest_peek_event(
        pf | a,
        f,
        EvKey(KeyPressOf(key_code(KeyEscape), None_vt(), peek_mods(false, false)))
    )
    val closed = not(selftest_peek_shown(a))
in
    @(
        peek_take_is(down, PeekTaken) andalso kept,
        peek_take_is(outside, PeekPassed),
        peek_take_is(moved, PeekTaken) andalso peek_take_is(up, PeekTaken) andalso selected,
        peek_take_is(copied, PeekCopied) andalso clip,
        double andalso peek_take_is(word_copied, PeekCopied) andalso word,
        peek_take_is(escape, PeekTaken) andalso closed
    )
end

(* A click on the link in the box opens its note in the tab and closes the box. *)
fun selftest_peek_follow(pf: !Ingress | a: !App, f: !Font, r: !Rend, x: Px, y: Px): bool = let
    val rested = selftest_peek_rest(pf | a, f, r, x, y)
    val @(lx, ly) = peek_point_of(f, a, PEEK_LINK_AT)
    val clicked = selftest_peek_click(pf | a, f, lx, ly)
    val closed = not(selftest_peek_shown(a))
    val opened = selftest_peek_tab_is(a, "ucuncu.md")
    val () = println!(
        "event=link_peek_follow rested=",
        rested,
        " clicked=",
        clicked,
        " closed=",
        closed,
        " opened=",
        opened
    )
in
    rested andalso clicked andalso closed andalso opened
end

fun selftest_peek_select(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px
): PeekSelectChecks = let
    val rested = selftest_peek_rest(pf | a, f, r, x, y)
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
    val @(press, outside, drag, copy, word, escape) = selftest_peek_select_word(pf | a, f)
    val follow = selftest_peek_follow(pf | a, f, r, x, y)
    val () = println!(
        "event=link_peek_select press=",
        press,
        " outside=",
        outside,
        " drag=",
        drag,
        " copy=",
        copy,
        " word=",
        word,
        " escape=",
        escape,
        " follow=",
        follow
    )
in
    @{
        press = rested andalso press,
        outside = outside,
        drag = drag,
        copy = copy,
        word = word,
        escape = escape,
        follow = follow
    }
end

fun peek_select_ok(c: PeekSelectChecks): bool =
    c.press
        andalso c.outside
        andalso c.drag
        andalso c.copy
        andalso c.word
        andalso c.escape
        andalso c.follow

(* The link to the note there, found again on the first row (the page did not move). *)
fun selftest_peek_select_run(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val @(y, at) = (
        case+ a of
        | @APP(s) => let
                val y = selftest_peek_row(s, 0)
                val at = selftest_peek_find(f, r, s, y, "hedef")
                prval () = fold@(a)
            in
                @(y, at)
            end
    ): @(Px, Option_vt(Px))
in
    case+ at of
    | ~None_vt() => false
    | ~Some_vt(x) => peek_select_ok(selftest_peek_select(pf | a, f, r, x, y))
end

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
    val select = selftest_peek_select_run(pf | a, f, r)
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
        edit,
        " select=",
        select
    )
in
    peek_checks_ok(checks)
        andalso missing
        andalso wheel_off
        andalso external
        andalso edit
        andalso select
end

(* ---- Images: in the note, and as the link's target ------------------------------------ *)

(* A note whose text embeds an image shows the image at its own size (the box is laid out again
   until the image's bytes are answered) and the box ends at its last line of text; the box
   follows peek_lines both ways while it is open; a link to an image shows the image at the
   column's width, and an image higher than the box may be narrower, as high as the box. *)
macdef PEEK_IMAGE_W = 120
macdef PEEK_IMAGE_H = 60
macdef PEEK_SHORT_LINES = 3

(* v as a 32-bit little-endian word (v below 2^24 here, so its top byte is 0). *)
fun selftest_peek_le32{v:nat | v < 16777216}(b: &Buf >> _, v: int(v)): void = let
    val () = buf_push(b, arith_nmod(v, 256))
    val () = buf_push(b, arith_nmod(arith_ndiv(v, 256), 256))
    val () = buf_push(b, arith_ndiv(v, 65536))
in
    buf_push(b, 0)
end

fun selftest_peek_bytes{k:nat} .<k>. (b: &Buf >> _, k: int(k)): void =
    if k = 0 then
        ()
    else let
        val () = buf_push(b, 200)
    in
        selftest_peek_bytes(b, arith_sub(k, 1))
    end

(* A w x h 24-bit bitmap of one grey; 3 w is a multiple of four, so its rows need no padding. *)
fun selftest_peek_bitmap{w,h:pos | w <= 1000; h <= 1000}(
    pf: !Ingress | root: string,
    name: string,
    w: int(w),
    h: int(h)
): void = let
    val (pr | row) = arith_mul_bounded{3,1000}(3, w)
    prval () = arith_mul_nat_bound{3,1000}(pr)
    val (pm | pixels) = arith_mul_bounded{3000,1000}(row, h)
    prval () = arith_mul_nat_bound{3000,1000}(pm)
    var b = buf_make(64)
    val () = buf_push(b, 66)
    val () = buf_push(b, 77)
    val () = selftest_peek_le32(b, arith_add(54, pixels))
    val () = selftest_peek_le32(b, 0)
    val () = selftest_peek_le32(b, 54)
    val () = selftest_peek_le32(b, 40)
    val () = selftest_peek_le32(b, w)
    val () = selftest_peek_le32(b, h)
    val () = buf_push(b, 1)
    val () = buf_push(b, 0)
    val () = buf_push(b, 24)
    val () = buf_push(b, 0)
    val () = selftest_peek_le32(b, 0)
    val () = selftest_peek_le32(b, pixels)
    val () = selftest_peek_le32(b, 0)
    val () = selftest_peek_le32(b, 0)
    val () = selftest_peek_le32(b, 0)
    val () = selftest_peek_le32(b, 0)
    val () = selftest_peek_bytes(b, pixels)
    val () = selftest_peek_note(pf | root, name, b)
in
    buf_free(b)
end

(* The images (one below the column, one wider, one higher than the box may be, one far higher)
   and the notes: a short one that begins with an image, a long one that begins with it, one
   that is the far higher image alone, and the source. *)
fun selftest_peek_img_vault(pf: !Ingress | root: string): void = let
    val () = selftest_scroll_dir(pf | root, "peek-img-vault")
    val () = selftest_peek_bitmap(pf | root, "peek-img-vault/resim.bmp", PEEK_IMAGE_W, PEEK_IMAGE_H)
    val () = selftest_peek_bitmap(pf | root, "peek-img-vault/genis.bmp", 600, 100)
    val () = selftest_peek_bitmap(pf | root, "peek-img-vault/boylu.bmp", 100, 400)
    val () = selftest_peek_bitmap(pf | root, "peek-img-vault/dikey.bmp", 100, 1000)
    val () = selftest_peek_text(pf | root, "peek-img-vault/dikey.md", "![[dikey.bmp]]\n")
    val () =
        selftest_peek_text(pf | root, "peek-img-vault/kisa.md", "![[resim.bmp]]\nbir\niki\nüç\n")
    var body = buf_make(4096)
    val () = buffer_append_string(body, "![[resim.bmp]]\n")
    val () = selftest_peek_lines(body, 60)
    val () = selftest_peek_note(pf | root, "peek-img-vault/uzun.md", body)
    val () = buf_free(body)
in
    selftest_peek_text(
        pf | root,
        "peek-img-vault/kaynak.md",
        "[[kisa]] ve [[uzun]] ve [[genis.bmp|Geniş]] ve [[boylu.bmp]] ve [[dikey]]\n"
    )
end

fun selftest_peek_img_state(pf: !Ingress | root: string): App_record = let
    val () = selftest_peek_img_vault(pf | root)
    val vault = selftest_fixture_path(root, "peek-img-vault")
    val source = selftest_fixture_path(root, "peek-img-vault/kaynak.md")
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

fun selftest_peek_lines_set(a: !App, lines: PeekLines): void =
    case+ a of
    | @APP(s) => let
            val () = s.run := opt_set(s.run, OptPeekLines, lines)
        in
            fold@(a)
        end

fun selftest_peek_frames{k:nat} .<k>. (
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    k: int(k)
): void =
    if k = 0 then
        ()
    else let
        val () = selftest_peek_frame(pf | a, f, r)
    in
        selftest_peek_frames(pf | a, f, r, arith_sub(k, 1))
    end

(* What the open box shows: the kind of its note, the height of the image in it (0 for none),
   the layout's height and the box's size. *)
datatype PeekShows =
      PeekShowsNote
    | PeekShowsImage
    | PeekShowsOther

typedef PeekSeen = @{
    shows = PeekShows,
    image = int,
    laid = Nat,
    w = PxNat,
    h = PxSumNat
}

fun peek_image_height{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = let
    val @(_, ih) = node_y_height(d, find_img(d, 0))
in
    ih
end

fun peek_seen_note(a: !App): PeekSeen =
    case+ a of
    | @APP(s) => let
            val box = s.peek.box
            val seen = (
                case+ s.peek_note of
                | PeekNoteHeld(child, _, _, laid) => @{
                        shows = PeekShowsNote,
                        image = peek_image_height(child),
                        laid = laid.height,
                        w = box.w,
                        h = box.h
                    }
                | PeekNoteImage(image, _, laid, _) => @{
                        shows = PeekShowsImage,
                        image = peek_image_height(image),
                        laid = laid.height,
                        w = box.w,
                        h = box.h
                    }
                | PeekNoteNone() => @{shows = PeekShowsOther, image = 0, laid = 0, w = 0, h = 0}
                | PeekNoteMissing() => @{shows = PeekShowsOther, image = 0, laid = 0, w = 0, h = 0}
            ): PeekSeen
            prval () = fold@(a)
        in
            seen
        end

fun selftest_peek_seen(a: !App, tag: string): PeekSeen = let
    val seen = peek_seen_note(a)
    val () = println!(
        "event=link_peek_image_seen tag=",
        tag,
        " image=",
        seen.image,
        " laid=",
        seen.laid,
        " box_w=",
        seen.w,
        " box_h=",
        seen.h
    )
in
    seen
end

fun peek_shows_note(v: PeekSeen): bool =
    case+ v.shows of
    | PeekShowsNote() => true
    | PeekShowsImage() => false
    | PeekShowsOther() => false

fun peek_shows_image(v: PeekSeen): bool =
    case+ v.shows of
    | PeekShowsImage() => true
    | PeekShowsNote() => false
    | PeekShowsOther() => false

(* The box is as high as the layout: nothing is left empty below it. *)
fun peek_seen_fits(v: PeekSeen): bool = ieq(arith_sub(v.h, 16), v.laid)

(* The box of the rows chosen: lines rows and its padding. *)
fun peek_seen_rows(v: PeekSeen, lines: PeekLines, lh: PxNat): bool = let
    val (pf | rows) = arith_mul_bounded{PEEK_LINES_MAX,PX_MAX}(lines, lh)
    prval () = arith_mul_nat_bound{PEEK_LINES_MAX,PX_MAX}(pf)
in
    ieq(v.h, arith_add(rows, 16))
end

(* The document's line height: the rows the reading view lays the note out in. *)
fun selftest_peek_doc_lh(f: !Font, a: !App): PxNat =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.doc_fontpx)
            val lh = peek_test_row_h(f)
            val () = font_set_px(f, s.fontpx)
            prval () = fold@(a)
        in
            lh
        end

(* Where the link to want is on the first row of the drawn note. *)
fun selftest_peek_img_point(a: !App, f: !Font, r: !Rend, want: string): @(Px, Option_vt(Px)) =
    case+ a of
    | @APP(s) => let
            val y = selftest_peek_row(s, 0)
            val at = selftest_peek_find(f, r, s, y, want)
            prval () = fold@(a)
        in
            @(y, at)
        end

(* The link to want: a rest on it opens its box at lines rows, and the frames after it settle
   what the box shows. *)
fun selftest_peek_img_open(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    want: string,
    lines: PeekLines
): bool = let
    val @(y, at) = selftest_peek_img_point(a, f, r, want)
    val () = selftest_peek_lines_set(a, lines)
in
    case+ at of
    | ~None_vt() => false
    | ~Some_vt(x) => let
            val rested = selftest_peek_rest(pf | a, f, r, x, y)
            val () = selftest_peek_frames(pf | a, f, r, 24)
        in
            rested andalso selftest_peek_shown(a)
        end
end

(* What the box of the link to want shows once opened at lines rows (PeekShowsOther when no box
   opened); the box is closed again. *)
fun selftest_peek_img_seen(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    want: string,
    lines: PeekLines
): PeekSeen =
    if selftest_peek_img_open(pf | a, f, r, want, lines) then let
        val v = selftest_peek_seen(a, want)
        val () = app_link_peek_dismiss(a)
    in
        v
    end else
        @{shows = PeekShowsOther, image = 0, laid = 0, w = 0, h = 0}

(* The short note: the image at its size, then its three lines, and the box ends there. *)
fun peek_img_short_ok(v: PeekSeen, lh: PxNat): bool = let
    val text = arith_add(PEEK_IMAGE_H, arith_mul(PEEK_SHORT_LINES, lh))
in
    peek_shows_note(v)
        andalso ieq(v.image, PEEK_IMAGE_H)
        andalso ieq(v.laid, text)
        andalso peek_seen_fits(v)
end

(* The long note: the box follows the rows chosen while it is open, down, up and down again. *)
fun selftest_peek_img_lines(pf: !Ingress | a: !App, f: !Font, r: !Rend, lh: PxNat): bool =
    if selftest_peek_img_open(pf | a, f, r, "uzun", PEEK_TEST_LINES) then let
        val ten = selftest_peek_seen(a, "lines10")
        val () = selftest_peek_lines_set(a, 20)
        val () = selftest_peek_frame(pf | a, f, r)
        val twenty = selftest_peek_seen(a, "lines20")
        val () = selftest_peek_lines_set(a, PEEK_TEST_LINES)
        val () = selftest_peek_frame(pf | a, f, r)
        val back = selftest_peek_seen(a, "lines10_again")
        val () = app_link_peek_dismiss(a)
    in
        ieq(ten.image, PEEK_IMAGE_H)
            andalso peek_seen_rows(ten, PEEK_TEST_LINES, lh)
            andalso peek_seen_rows(twenty, 20, lh)
            andalso peek_seen_rows(back, PEEK_TEST_LINES, lh)
    end else
        false

(* A link to an image wider than the column: shown at the column's width (a box as wide as a
   note's, column), scaled down keeping its aspect (600 x 100 is less than 100 high there). *)
fun peek_img_wide_ok(v: PeekSeen, column: PxNat): bool =
    peek_shows_image(v)
        andalso ieq(v.w, column)
        andalso igt(v.image, 0)
        andalso ilt(v.image, 100)
        andalso ieq(v.laid, v.image)
        andalso peek_seen_fits(v)

(* A link to an image higher than the box may be: shown narrower, at most as high as the box
   may be (and more than half of it), the box as high as the image. *)
fun peek_img_tall_ok(v: PeekSeen, column: PxNat, lh: PxNat): bool = let
    val (pm | most) = arith_mul_bounded{PEEK_LINES_MAX,PX_MAX}(PEEK_TEST_LINES, lh)
    prval () = arith_mul_nat_bound{PEEK_LINES_MAX,PX_MAX}(pm)
in
    peek_shows_image(v)
        andalso ilt(v.w, column)
        andalso ile(v.image, most)
        andalso igt(v.image, arith_ndiv(most, 2))
        andalso peek_seen_fits(v)
end

(* A note that is an image far higher than the box may be: the image is laid out and drawn at
   most as high as the box may be (and more than half of it), so the box shows all of it and
   needs no scroll (it is as high as the note). *)
fun peek_img_in_note_ok(v: PeekSeen, lh: PxNat): bool = let
    val (pm | most) = arith_mul_bounded{PEEK_LINES_MAX,PX_MAX}(PEEK_TEST_LINES, lh)
    prval () = arith_mul_nat_bound{PEEK_LINES_MAX,PX_MAX}(pm)
in
    peek_shows_note(v)
        andalso ile(v.image, most)
        andalso igt(v.image, arith_ndiv(most, 2))
        andalso ile(v.laid, most)
        andalso peek_seen_fits(v)
end

fun selftest_peek_images_run(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_peek_choose(a)
    val () = selftest_peek_frames(pf | a, f, r, 2)
    val lh = selftest_peek_doc_lh(f, a)
    val short = selftest_peek_img_seen(pf | a, f, r, "kisa", 40)
    val lines = selftest_peek_img_lines(pf | a, f, r, lh)
    val wide = selftest_peek_img_seen(pf | a, f, r, "genis.bmp", PEEK_TEST_LINES)
    val tall = selftest_peek_img_seen(pf | a, f, r, "boylu.bmp", PEEK_TEST_LINES)
    val in_note = selftest_peek_img_seen(pf | a, f, r, "dikey", PEEK_TEST_LINES)
    val short_ok = peek_img_short_ok(short, lh)
    val wide_ok = peek_img_wide_ok(wide, short.w)
    val tall_ok = peek_img_tall_ok(tall, short.w, lh)
    val in_note_ok = peek_img_in_note_ok(in_note, lh)
    val () = println!(
        "event=link_peek_images short=",
        short_ok,
        " lines=",
        lines,
        " wide=",
        wide_ok,
        " tall=",
        tall_ok
    )
    val () = println!(
        "event=link_peek_image_in_note fits=",
        in_note_ok,
        " image=",
        in_note.image,
        " laid=",
        in_note.laid
    )
in
    short_ok andalso lines andalso wide_ok andalso tall_ok andalso in_note_ok
end

fun selftest_link_peek_images(pf: !Ingress | r: !Rend, root: string): bool = let
    val state = selftest_peek_img_state(pf | root)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    var app = APP(state)
    val ok = selftest_peek_images_run(pf | app, f, r)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    native andalso ok
end

(* ---- Wrapping at peek_columns, and an image inside the note ------------------------------ *)

(* The note's text wraps at the preview's column: a line of one unbroken run, a line with one
   long word, a table row with a long cell and a code block line each take more than one row,
   and no offset of them is drawn right of the column; an image wider than the column inside
   the note is shown scaled down to the column, keeping its aspect. *)
macdef PEEK_WRAP_RUN = 300

fun selftest_peek_repeat{k:nat} .<k>. (body: &Buf >> _, text: string, k: int(k)): void =
    if k = 0 then
        ()
    else let
        val () = buffer_append_string(body, text)
    in
        selftest_peek_repeat(body, text, arith_sub(k, 1))
    end

(* Lines 1 (an unbroken run), 2 (a long word), 6 (a table row) and 9 (a code line) are long;
   line 11 embeds an image wider than the column. *)
fun selftest_peek_wrap_note(pf: !Ingress | root: string): void = let
    var body = buf_make(4096)
    val () = buffer_append_string(body, "# Sarma\n")
    val () = selftest_peek_repeat(body, "x", PEEK_WRAP_RUN)
    val () = buffer_append_string(body, "\nkısa sözler ")
    val () = selftest_peek_repeat(body, "k", 150)
    val () = buffer_append_string(body, " son\n\n| a | b |\n|---|---|\n| ")
    val () = selftest_peek_repeat(body, "t", 150)
    val () = buffer_append_string(body, " | kısa |\n\n```\n")
    val () = selftest_peek_repeat(body, "c", 200)
    val () = buffer_append_string(body, "\n```\n![[genis.bmp]]\n")
    val () = selftest_peek_note(pf | root, "peek-wrap-vault/sarma.md", body)
in
    buf_free(body)
end

fun selftest_peek_wrap_state(pf: !Ingress | root: string): App_record = let
    val () = selftest_scroll_dir(pf | root, "peek-wrap-vault")
    val () = selftest_peek_bitmap(pf | root, "peek-wrap-vault/genis.bmp", 600, 100)
    val () = selftest_peek_wrap_note(pf | root)
    val () = selftest_peek_text(pf | root, "peek-wrap-vault/kaynak.md", "[[sarma]] ve metin\n")
    val vault = selftest_fixture_path(root, "peek-wrap-vault")
    val source = selftest_fixture_path(root, "peek-wrap-vault/kaynak.md")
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

(* The rightmost x of the offsets first .. at (from the column's left edge), walked down. *)
fun peek_line_widest{nD1,tD1:nat}{b,a:nat | b <= a} .<a-b>. (
    f: !Font,
    d: !DocOf(nD1, tD1),
    first: int(b),
    at: int(a),
    widest: int,
    scratch: &Buf >> _
): int = let
    val p = visual_offset_point(f, d, at, 0, 0, 0, scratch)
    val far = imax(widest, p.x)
in
    if at <= first then
        far
    else
        peek_line_widest(f, d, first, arith_sub(at, 1), far, scratch)
end

(* Line k of d (line k1 follows it): the y of its first and last character (more than one row
   when the last is lower) and the rightmost x of its offsets. *)
fun peek_line_shape{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    k: Nat,
    k1: Nat,
    scratch: &Buf >> _
): @(int, int, int) = let
    val first = doc_line_start(d, k)
    val next = doc_line_start(d, k1)
in
    if next > first then
        if arith_sub(next, first) > 1 then let
            val last = arith_sub(next, 2)
            val top = visual_offset_point(f, d, first, 0, 0, 0, scratch)
            val bottom = visual_offset_point(f, d, last, 0, 0, 0, scratch)
            val widest = peek_line_widest(f, d, first, last, 0, scratch)
        in
            @(top.y, bottom.y, widest)
        end else
            @(0, 0, 0)
    else
        @(0, 0, 0)
end

(* Line k (followed by k1) wraps (more than one row) and no offset of it is right of the
   column. *)
fun peek_line_wraps{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    k: Nat,
    k1: Nat,
    column: int,
    tag: string
): bool = let
    var scratch = buf_make(256)
    val @(top, bottom, widest) = peek_line_shape(f, d, k, k1, scratch)
    val () = buf_free(scratch)
    val () = println!(
        "event=link_peek_wrap line=",
        tag,
        " top=",
        top,
        " bottom=",
        bottom,
        " widest=",
        widest,
        " column=",
        column
    )
in
    igt(bottom, top) andalso ile(widest, column)
end

typedef PeekWrapSeen = @{
    run = bool,
    word = bool,
    table = bool,
    code = bool,
    image = int,
    laid = Nat
}

fun peek_wrap_none(): PeekWrapSeen =
    @{run = false, word = false, table = false, code = false, image = 0, laid = 0}

(* What the held note's layout shows: each long line wraps inside the column, the image's
   height. The font is at the document's size while the rows are read. *)
fun peek_wrap_seen(f: !Font, a: !App): PeekWrapSeen =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.doc_fontpx)
            val seen = (
                case+ s.peek_note of
                | PeekNoteHeld(child, _, _, laid) => let
                        val w = laid.width
                    in
                        @{
                            run = peek_line_wraps(f, child, 1, 2, w, "run"),
                            word = peek_line_wraps(f, child, 2, 3, w, "word"),
                            table = peek_line_wraps(f, child, 6, 7, w, "table"),
                            code = peek_line_wraps(f, child, 9, 10, w, "code"),
                            image = peek_image_height(child),
                            laid = w
                        }
                    end
                | PeekNoteImage(_, _, _, _) => peek_wrap_none()
                | PeekNoteNone() => peek_wrap_none()
                | PeekNoteMissing() => peek_wrap_none()
            ): PeekWrapSeen
            val () = font_set_px(f, s.fontpx)
            prval () = fold@(a)
        in
            seen
        end

(* The column is exactly peek_columns (50, the default) zero advances: the width editor_colw
   gives a document column of 50. *)
fun selftest_peek_column(f: !Font, r: !Rend, a: !App, laid: Nat): bool =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.doc_fontpx)
            val column = editor_colw(f, r, 0, 100000, 50)
            val () = font_set_px(f, s.fontpx)
            val chosen = ieq(s.run.peek_columns, PEEK_COLUMNS_DEFAULT)
            prval () = fold@(a)
        in
            chosen andalso ieq(column, laid)
        end

fun selftest_peek_wrap_run(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_peek_frames(pf | a, f, r, 2)
    val opened = selftest_peek_img_open(pf | a, f, r, "sarma", PEEK_LINES_MAX_VALUE)
    val seen = peek_wrap_seen(f, a)
    val column = selftest_peek_column(f, r, a, seen.laid)
    val () = app_link_peek_dismiss(a)
    (* 600 x 100 at a column narrower than 600: less than 100 high *)
    val image = igt(seen.image, 9) andalso ilt(seen.image, 100)
    val () = println!(
        "event=link_peek_wrap opened=",
        opened,
        " column=",
        column,
        " run=",
        seen.run,
        " word=",
        seen.word,
        " table=",
        seen.table,
        " code=",
        seen.code,
        " image=",
        seen.image
    )
in
    opened
        andalso column
        andalso seen.run
        andalso seen.word
        andalso seen.table
        andalso seen.code
        andalso image
end

fun selftest_link_peek_wrap(pf: !Ingress | r: !Rend, root: string): bool = let
    val state = selftest_peek_wrap_state(pf | root)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    var app = APP(state)
    val ok = selftest_peek_wrap_run(pf | app, f, r)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    native andalso ok
end

(* ---- Rows: the box shows the note's rows where its layout puts them --------------------

   The box lays the note out and draws it as a tab's page is (the reading view): its lines are
   as high as the rows drawn in them, so a short note's last line (one that wraps too) ends
   inside the box, and a long note scrolled to its end shows its last row with no two rows
   drawn over each other (an image line, a link line, a long right-to-left paragraph and a long
   paragraph that wrap). *)
macdef PEEK_ROWS_WHEEL = 200

fun selftest_peek_rows_state(pf: !Ingress | root: string): App_record = let
    val () = selftest_scroll_dir(pf | root, "peek-rows-vault")
    val () =
        selftest_peek_bitmap(pf | root, "peek-rows-vault/resim.bmp", PEEK_IMAGE_W, PEEK_IMAGE_H)
    var short = buf_make(1024)
    val () = buffer_append_string(short, "![[resim.bmp]]\nbir\niki\nüç\n")
    val () = selftest_peek_repeat(short, "son satır sarılır ", 8)
    val () = buffer_append_string(short, "\n")
    val () = selftest_peek_note(pf | root, "peek-rows-vault/kisa.md", short)
    val () = buf_free(short)
    var long = buf_make(8192)
    val () =
        buffer_append_string(long, "[bağlantı](https://example.com)\n\n[[resim.bmp|Resim]]\n\n")
    val () = selftest_peek_repeat(long, "سبحان الله والحمد لله ", 30)
    val () = buffer_append_string(long, "\n\n")
    val () = selftest_peek_repeat(long, "uzun bir paragraf sütunda sarılır ", 20)
    val () = buffer_append_string(long, "\n")
    val () = selftest_peek_note(pf | root, "peek-rows-vault/uzun.md", long)
    val () = buf_free(long)
    val () = selftest_peek_text(pf | root, "peek-rows-vault/kaynak.md", "[[kisa]] ve [[uzun]]\n")
    val vault = selftest_fixture_path(root, "peek-rows-vault")
    val source = selftest_fixture_path(root, "peek-rows-vault/kaynak.md")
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

(* The bottom of the row that holds offset p (a line break: the end of its line's last row),
   drawn from oy scrolled up by scroll: visual_offset_point puts the row's top at oy, and one
   row height lower is its bottom. *)
fun peek_row_bottom{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    p: int,
    row: PxNat,
    scroll: int,
    scratch: &Buf >> _
): int = let
    val point = visual_offset_point(f, d, p, 0, row, scroll, scratch)
in
    point.y
end

(* The line break that ends line k, whose next line starts at next (the line's own start when
   it is empty at the text's start). *)
fun peek_line_break(next: Nat): Nat = if next > 0 then arith_sub(next, 1) else 0

(* No row of line k ends below the first row of line k + 1, for each line from k on. *)
fun peek_rows_apart{nD1,tD1:nat}{k,n:nat | k <= n; n <= DOC_LINE_MAX} .<n-k>. (
    f: !Font,
    d: !DocOf(nD1, tD1),
    row: PxNat,
    k: int(k),
    n: int(n),
    scratch: &Buf >> _
): bool =
    if arith_add(k, 1) >= n then
        true
    else let
        val next = doc_line_start(d, arith_add(k, 1))
        val bottom = peek_row_bottom(f, d, peek_line_break(next), row, 0, scratch)
        val top = visual_offset_point(f, d, next, 0, 0, 0, scratch)
    in
        if igt(bottom, top.y) then let
            val () = println!(
                "event=link_peek_rows status=overlap line=",
                k,
                " bottom=",
                bottom,
                " next_top=",
                top.y
            )
        in
            false
        end else
            peek_rows_apart(f, d, row, arith_add(k, 1), n, scratch)
    end

(* What the box shows of the held note: whether its rows are apart, the bottom of its last row
   of text in the note and in the box (from the box's inner top), its laid out height, how far
   it is scrolled and the box's inner height. *)
typedef PeekRowsSeen = @{
    apart = bool,
    last = int,
    shown = int,
    height = int,
    scroll = int,
    inner = int
}

fun peek_rows_none(): PeekRowsSeen =
    @{apart = false, last = 0, shown = 0, height = 0, scroll = 0, inner = 0}

fun peek_rows_held{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    laid: PeekLaid,
    box: PeekFrame
): PeekRowsSeen = let
    val row = peek_test_row_h(f)
    var scratch = buf_make(256)
    val apart = peek_rows_apart(f, d, row, 0, doc_nlines(d), scratch)
    val end_break = peek_line_break(doc_text_len(d))
    val last = peek_row_bottom(f, d, end_break, row, 0, scratch)
    val shown = peek_row_bottom(f, d, end_break, row, laid.scroll, scratch)
    val () = buf_free(scratch)
in
    @{
        apart = apart,
        last = last,
        shown = shown,
        height = laid.height,
        scroll = laid.scroll,
        inner = arith_sub(box.h, 16)
    }
end

fun peek_rows_seen(f: !Font, a: !App, tag: string): PeekRowsSeen =
    case+ a of
    | @APP(s) => let
            val () = font_set_px(f, s.doc_fontpx)
            val seen = (
                case+ s.peek_note of
                | PeekNoteHeld(child, _, _, laid) => peek_rows_held(f, child, laid, s.peek.box)
                | PeekNoteImage(_, _, _, _) => peek_rows_none()
                | PeekNoteNone() => peek_rows_none()
                | PeekNoteMissing() => peek_rows_none()
            ): PeekRowsSeen
            val () = font_set_px(f, s.fontpx)
            val () = println!(
                "event=link_peek_rows tag=",
                tag,
                " apart=",
                seen.apart,
                " last=",
                seen.last,
                " shown=",
                seen.shown,
                " height=",
                seen.height,
                " scroll=",
                seen.scroll,
                " inner=",
                seen.inner
            )
            prval () = fold@(a)
        in
            seen
        end

(* The last row of text is in the box: it ends inside the layout, below the box's top and above
   its bottom. *)
fun peek_rows_last_shown(v: PeekRowsSeen): bool =
    ile(v.last, v.height) andalso igt(v.shown, 0) andalso ile(v.shown, v.inner)

(* The short note: its box holds all of it (no scroll), its wrapped last line inside. *)
fun selftest_peek_rows_short(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool =
    if selftest_peek_img_open(pf | a, f, r, "kisa", PEEK_TEST_LINES) then let
        val v = peek_rows_seen(f, a, "short")
        val () = app_link_peek_dismiss(a)
    in
        v.apart
            andalso ieq(v.scroll, 0)
            andalso ige(v.inner, v.height)
            andalso peek_rows_last_shown(v)
    end else
        false

(* The long note scrolled to its end by the wheel: its rows apart, its last row in the box. *)
fun selftest_peek_rows_long(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool =
    if selftest_peek_img_open(pf | a, f, r, "uzun", PEEK_TEST_LINES) then let
        val @(x, y) = selftest_peek_box_point(a)
        val notch = selftest_peek_notch(BtnWheelDown, x, y)
        val used = selftest_peek_notches(pf | a, f, r, notch, PEEK_ROWS_WHEEL)
        val v = peek_rows_seen(f, a, "long")
        val () = app_link_peek_dismiss(a)
    in
        used andalso v.apart andalso igt(v.scroll, 0) andalso peek_rows_last_shown(v)
    end else
        false

fun selftest_link_peek_rows(pf: !Ingress | r: !Rend, root: string): bool = let
    val state = selftest_peek_rows_state(pf | root)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    var app = APP(state)
    val () = selftest_peek_choose(app)
    val () = selftest_peek_frames(pf | app, f, r, 2)
    val short = selftest_peek_rows_short(pf | app, f, r)
    val long = selftest_peek_rows_long(pf | app, f, r)
    val () = println!("event=link_peek_rows short=", short, " long=", long)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    native andalso short andalso long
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
    val images = selftest_link_peek_images(pf | r, root)
    val wrap = selftest_link_peek_wrap(pf | r, root)
    val rows = selftest_link_peek_rows(pf | r, root)
in
    if native andalso ok andalso images andalso wrap andalso rows then
        1
    else
        0
end
