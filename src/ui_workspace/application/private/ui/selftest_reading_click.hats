(* A click on a link in reading mode opens its note the way a click in edit mode does: a
   markdown link whose target is a path of the vault (no extension, non-ASCII letters, a
   .md suffix, %20 for a space) and a wiki link. The link is found where it is drawn (the
   hit test of the link box, link_peek_find), pressed and released at that point, and the
   tab in place must then hold the note the link names. *)
macdef CLICK_TEST_W = 1000
macdef CLICK_TEST_H = 700

fun selftest_click_vault(pf: !Ingress | root: string): void = let
    val () = selftest_scroll_dir(pf | root, "click-vault")
    val () = selftest_scroll_dir(pf | root, "click-vault/din")
    val () = selftest_scroll_dir(pf | root, "click-vault/din/okunuş")
    val () = selftest_peek_text(pf | root, "click-vault/din/okunuş/dad.md", "# Dad\nhedef\n")
    val () = selftest_peek_text(pf | root, "click-vault/din/okunuş/kaf.md", "# Kaf\nhedef\n")
    val () = selftest_peek_text(pf | root, "click-vault/din/okunuş/ayn.md", "# Ayn\nhedef\n")
    val () =
        selftest_peek_text(pf | root, "click-vault/gomu.md", "gömülü sa[d](din/okunuş/dad)tır\n")
in
    selftest_peek_text(pf | root, "click-vault/din/a b.md", "# Boşluk\nhedef\n")
end

fun selftest_click_state(pf: !Ingress | root: string, name: string, text: string): App_record = let
    val () = selftest_peek_text(pf | root, name, text)
    val vault = selftest_fixture_path(root, "click-vault")
    val source = selftest_fixture_path(root, name)
    val tabs = app_tabs_open(pf | TNil(), source)
in
    selftest_app_make(pf | vault, tabs, ViewRead())
end

(* Where the link to rel is drawn on the first row of the note. *)
fun selftest_click_point(a: !App, f: !Font, r: !Rend, rel: string): Option_vt(@(Px, Px)) =
    case+ a of
    | @APP(s) => let
            val y = selftest_peek_row(s, 0)
            val found = selftest_peek_find(f, r, s, y, rel)
            prval () = fold@(a)
        in
            case+ found of
            | ~Some_vt(x) => Some_vt(@(x, y))
            | ~None_vt() => None_vt()
        end

fun selftest_click_pointer(x: Px, y: Px): Pointer =
    @{btn = BtnLeft(), x = x, y = y, mods = @{ctrl = false, shift = false, alt = false}}

fun selftest_click_press(pf: !Ingress | a: !App, f: !Font, r: !Rend, x: Px, y: Px): void = let
    val b = selftest_click_pointer(x, y)
    val rest = app_press(pf | a, f, b, CLICK_TEST_W, CLICK_TEST_H)
    val fx = app_press_rest(pf | a, f, r, b, CLICK_TEST_W, CLICK_TEST_H, rest)
in
    app_release(pf | a, b, CLICK_TEST_W)
end

(* The tab in place now holds the file at path. *)
fun selftest_click_opened(a: !App, path: !Buf): bool =
    case+ a of
    | @APP(s) => let
            val same = tabs_idx_path_eq(s.tabs, s.active, path)
            prval () = fold@(a)
        in
            same
        end

(* Two frames lay the note out; the link is pressed where it is drawn. *)
fun selftest_click_run(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    rel: string,
    want: !Buf
): bool = let
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
in
    case+ selftest_click_point(a, f, r, rel) of
    | ~Some_vt(@(x, y)) => let
            val () = selftest_click_press(pf | a, f, r, x, y)
        in
            selftest_click_opened(a, want)
        end
    | ~None_vt() => false
end

fun selftest_click_case(
    pf: !Ingress | r: !Rend,
    root: string,
    label: string,
    name: string,
    text: string,
    rel: string,
    target: string
): bool = let
    val state = selftest_click_state(pf | root, name, text)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    var app = APP(state)
    val want = selftest_fixture_path(root, target)
    val ok = selftest_click_run(pf | app, f, r, rel, want)
    val () = println!("event=reading_click case=", label, " opened=", ok)
    val () = buf_free(want)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    native andalso ok
end

(* ---- Where on a link the press lands ------------------------------------------------

   A link is often one letter inside a word, bold, or right beside another link. A press
   anywhere on its letter opens it: at the left edge of its drawn span, in its middle and at
   its right edge less one; a press just before it or at its right edge (the next letter) does
   not. The span is the one the link box hit test gives (left, right) on the row it is drawn. *)
datatype ClickAt =
      ClickLeft
    | ClickMiddle
    | ClickRight
    | ClickBefore
    | ClickAfter

fun click_at_name(at: ClickAt): string =
    case+ at of
    | ClickLeft() => "left"
    | ClickMiddle() => "middle"
    | ClickRight() => "right"
    | ClickBefore() => "before"
    | ClickAfter() => "after"

(* A press there opens the link (else the note stays). *)
fun click_at_opens(at: ClickAt): bool =
    case+ at of
    | ClickLeft() => true
    | ClickMiddle() => true
    | ClickRight() => true
    | ClickBefore() => false
    | ClickAfter() => false

(* The first coordinate from x on that is at least v (1000 at most). *)
fun selftest_click_reach{x:nat | x <= 1000} .<1000-x>. (
    x: int(x),
    v: CaretX
): [r:nat | x <= r; r <= 1000] int(r) =
    if x >= 1000 then
        x
    else if x >= v then
        x
    else
        selftest_click_reach(arith_add(x, 1), v)

(* The middle of [a, b]: both ends move in until they meet. *)
fun selftest_click_mid{a,b:nat | a <= b; b <= 1000} .<b-a>. (
    a: int(a),
    b: int(b)
): [r:nat | r <= 1000] int(r) =
    if arith_sub(b, a) <= 1 then
        a
    else
        selftest_click_mid(arith_add(a, 1), arith_sub(b, 1))

(* The x pressed for `at` on the span [left, right). *)
fun selftest_click_x(at: ClickAt, left: CaretX, right: CaretX): Px = let
    val l = selftest_click_reach(0, left)
    val e = selftest_click_reach(l, right)
in
    case+ at of
    | ClickLeft() => l
    | ClickMiddle() => selftest_click_mid(l, e)
    | ClickRight() => arith_sub(e, 1)
    | ClickBefore() => arith_sub(l, 1)
    | ClickAfter() => e
end

typedef ClickSpan = @{
    left = CaretX,
    right = CaretX,
    y = Px,
    row = natLt(12)
}

(* The span of the link to want on row y, from x on. *)
fun selftest_click_scan{x:nat | x <= 1000} .<1000-x>. (
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    x: int(x),
    y: Px,
    want: string
): Option_vt(@(CaretX, CaretX)) =
    if x >= 1000 then
        None_vt()
    else let
        val @(tab, spot) = link_peek_find(f, r, s, CLICK_TEST_W, x, y)
        val hit =
            link_spot_is_note(spot) andalso ieq(c_strcmp(buffer_c_string(s.peek_rel), want), 0)
    in
        if hit then
            Some_vt(@(spot.left, spot.right))
        else
            selftest_click_scan(f, r, s, arith_add(x, 1), y, want)
    end

(* The first of the rows k.. (a line height apart, row k at y) the link to want is drawn on. *)
fun selftest_click_rows{k:nat | k <= 12}{y:nat | y <= 1000} .<12-k>. (
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    y: int(y),
    lh: PxNat,
    k: int(k),
    want: string
): Option_vt(ClickSpan) =
    if k >= 12 then
        None_vt()
    else
        case+ selftest_click_scan(f, r, s, 280, y, want) of
        | ~Some_vt(@(left, right)) => Some_vt(@{left = left, right = right, y = y, row = k})
        | ~None_vt() => let
                val next = selftest_click_reach(0, arith_add(y, lh))
            in
                selftest_click_rows(f, r, s, next, lh, arith_add(k, 1), want)
            end

fun selftest_click_span(a: !App, f: !Font, r: !Rend, want: string): Option_vt(ClickSpan) =
    case+ a of
    | @APP(s) => let
            val y0 = selftest_click_reach(0, selftest_peek_row(s, 0))
            val () = font_set_px(f, s.doc_fontpx)
            val lh = font_line_h(f)
            val found = selftest_click_rows(f, r, s, y0, lh, 0, want)
            val () = font_set_px(f, s.fontpx)
            prval () = fold@(a)
        in
            found
        end

(* Three frames lay the note (and what it embeds) out; the link to rel is pressed at `at`. The
   press opened the note at want, or (just off the link) the note at off (the note itself; for
   a link inside an embed, the embedded note, as a press anywhere on an embed opens it); the
   link is on row `row` or below. *)
fun selftest_click_spot_run(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    rel: string,
    at: ClickAt,
    row: Nat,
    want: !Buf,
    off: !Buf
): bool = let
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
in
    case+ selftest_click_span(a, f, r, rel) of
    | ~Some_vt(span) => let
            val x = selftest_click_x(at, span.left, span.right)
            val () = selftest_click_press(pf | a, f, r, x, span.y)
            val opened =
                if click_at_opens(at) then
                    selftest_click_opened(a, want)
                else
                    selftest_click_opened(a, off)
        in
            ige(span.row, row) andalso opened
        end
    | ~None_vt() => false
end

fun selftest_click_spot_case(
    pf: !Ingress | r: !Rend,
    root: string,
    label: string,
    name: string,
    text: string,
    rel: string,
    target: string,
    off: string,
    row: Nat,
    at: ClickAt
): bool = let
    val state = selftest_click_state(pf | root, name, text)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    var app = APP(state)
    val want = selftest_fixture_path(root, target)
    val source = selftest_fixture_path(root, off)
    val ok = selftest_click_spot_run(pf | app, f, r, rel, at, row, want, source)
    val () = println!("event=reading_click case=", label, " at=", click_at_name(at), " ok=", ok)
    val () = buf_free(want)
    val () = buf_free(source)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    native andalso ok
end

(* The link pressed at its left edge, middle and right edge less one. *)
fun selftest_click_on(
    pf: !Ingress | r: !Rend,
    root: string,
    label: string,
    name: string,
    text: string,
    rel: string,
    target: string,
    row: Nat
): bool = let
    val left =
        selftest_click_spot_case(pf | r, root, label, name, text, rel, target, name, row, ClickLeft)
    val middle = selftest_click_spot_case(
        pf | r,
        root,
        label,
        name,
        text,
        rel,
        target,
        name,
        row,
        ClickMiddle
    )
    val right = selftest_click_spot_case(
        pf | r,
        root,
        label,
        name,
        text,
        rel,
        target,
        name,
        row,
        ClickRight
    )
in
    left andalso middle andalso right
end

(* And just off it, on both sides: nothing opens. *)
fun selftest_click_around(
    pf: !Ingress | r: !Rend,
    root: string,
    label: string,
    name: string,
    text: string,
    rel: string,
    target: string,
    off: string,
    row: Nat
): bool = let
    val on = selftest_click_on(pf | r, root, label, name, text, rel, target, row)
    val before = selftest_click_spot_case(
        pf | r,
        root,
        label,
        name,
        text,
        rel,
        target,
        off,
        row,
        ClickBefore
    )
    val after =
        selftest_click_spot_case(pf | r, root, label, name, text, rel, target, off, row, ClickAfter)
in
    on andalso before andalso after
end

(* A rest on the middle of the link to rel shows its note's box (the link inside an embed is
   found by the hover the way a click finds it). *)
fun selftest_click_peek_run(pf: !Ingress | a: !App, f: !Font, r: !Rend, rel: string): bool = let
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
in
    case+ selftest_click_span(a, f, r, rel) of
    | ~Some_vt(span) => let
            val x = selftest_click_x(ClickMiddle, span.left, span.right)
            val rested = selftest_peek_rest(pf | a, f, r, x, span.y)
        in
            rested andalso selftest_peek_shown(a)
        end
    | ~None_vt() => false
end

fun selftest_click_peek_case(
    pf: !Ingress | r: !Rend,
    root: string,
    label: string,
    name: string,
    text: string,
    rel: string
): bool = let
    val state = selftest_click_state(pf | root, name, text)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    var app = APP(state)
    val shown = selftest_click_peek_run(pf | app, f, r, rel)
    val () = println!("event=reading_click case=", label, " shown=", shown)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    native andalso shown
end

(* One-letter links inside words, bold, side by side, on a wrapped row, and inside an embed. *)
fun selftest_click_letters(pf: !Ingress | r: !Rend, root: string): bool = let
    val inword = selftest_click_around(
        pf | r,
        root,
        "letter_in_word",
        "click-vault/s1.md",
        "ar[d](din/okunuş/dad)u kelime\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md",
        "click-vault/s1.md",
        0
    )
    val bold = selftest_click_around(
        pf | r,
        root,
        "bold_letter",
        "click-vault/s2.md",
        "sö[**q**](din/okunuş/kaf)udra kelime\n",
        "din/okunuş/kaf",
        "click-vault/din/okunuş/kaf.md",
        "click-vault/s2.md",
        0
    )
    val mark = selftest_click_around(
        pf | r,
        root,
        "apostrophe",
        "click-vault/s3.md",
        "ru['](din/okunuş/ayn)bil kelime\n",
        "din/okunuş/ayn",
        "click-vault/din/okunuş/ayn.md",
        "click-vault/s3.md",
        0
    )
    val first = selftest_click_on(
        pf | r,
        root,
        "adjacent_first",
        "click-vault/s4.md",
        "rı[**q**](din/okunuş/kaf)[**k**](din/okunuş/dad)il kelime\n",
        "din/okunuş/kaf",
        "click-vault/din/okunuş/kaf.md",
        0
    )
    val second = selftest_click_on(
        pf | r,
        root,
        "adjacent_second",
        "click-vault/s5.md",
        "rı[**q**](din/okunuş/kaf)[**k**](din/okunuş/dad)il kelime\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md",
        0
    )
    val wrapped = selftest_click_on(
        pf | r,
        root,
        "wrapped_row",
        "click-vault/s6.md",
        "birinci ikinci üçüncü dördüncü beşinci altıncı yedinci sekizinci dokuzuncu onuncu birinci ikinci üçüncü dördüncü beşinci altıncı yedinci sekizinci dokuzuncu onuncu birinci ikinci üçüncü dördüncü beşinci altıncı yedinci sekizinci dokuzuncu onuncu sa[**q**](din/okunuş/kaf)[d](din/okunuş/dad)ır son\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md",
        1
    )
    val embedded = selftest_click_around(
        pf | r,
        root,
        "in_embed",
        "click-vault/s7.md",
        "Önce\n\n![[gomu]]\n\nSonra\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md",
        "click-vault/gomu.md",
        1
    )
    val peeked = selftest_click_peek_case(
        pf | r,
        root,
        "in_embed_peek",
        "click-vault/s8.md",
        "Önce\n\n![[gomu]]\n\nSonra\n",
        "din/okunuş/dad"
    )
in
    inword
        andalso bold
        andalso mark
        andalso first
        andalso second
        andalso wrapped
        andalso embedded
        andalso peeked
end

(* ---- On a thing, and in the blank space level with it --------------------------------

   An embed, a link, a task's box and an image answer a press only where they are drawn
   (tabs_point_on). A press is at x from SPOT_LEFT pixels left of the text column (so below
   SPOT_LEFT it is in the margin), on the row-th line of the note. *)
macdef SPOT_LEFT = 100

typedef SpotPress = @{
    btn = Btn,
    x = natLte(1000),
    row = natLt(4)
}

fun selftest_spot_row{k:nat} .<k>. (y: Px, lh: PxNat, k: int(k)): Px =
    if k = 0 then
        y
    else
        selftest_spot_row(selftest_click_reach(0, arith_add(y, lh)), lh, arith_sub(k, 1))

fun selftest_spot_pointer(f: !Font, r: !Rend, s: &App_record >> _, p: SpotPress): Pointer = let
    val () = font_set_px(f, s.doc_fontpx)
    val sidew = side_open_w(s)
    val pw = arith_sub(CLICK_TEST_W, sidew)
    val column = tab_text_column(f, r, s.tabs, s.active, sidew, pw)
    val x = selftest_click_reach(0, arith_sub(arith_add(column.x, p.x), SPOT_LEFT))
    val lh = selftest_click_reach(0, font_pane_document_line_px(f, font_line_h(f)))
    val y = selftest_spot_row(selftest_peek_row(s, 0), lh, p.row)
    val () = font_set_px(f, s.fontpx)
in
    @{btn = p.btn, x = x, y = y, mods = @{ctrl = false, shift = false, alt = false}}
end

fun selftest_spot_press(pf: !Ingress | a: !App, f: !Font, r: !Rend, p: SpotPress): void = let
    val b = (
        case+ a of
        | @APP(s) => let
                val b = selftest_spot_pointer(f, r, s, p)
                prval () = fold@(a)
            in
                b
            end
    ): Pointer
    val rest = app_press(pf | a, f, b, CLICK_TEST_W, CLICK_TEST_H)
    val fx = app_press_rest(pf | a, f, r, b, CLICK_TEST_W, CLICK_TEST_H, rest)
    val () = app_release(pf | a, b, CLICK_TEST_W)
in
    selftest_peek_frame(pf | a, f, r)
end

(* What the press did. *)
datatype SpotSeen =
      SpotOpened
    | SpotTicked
    | SpotImageMenu
    | SpotNothing

fun spot_seen_name(seen: SpotSeen): string =
    case+ seen of
    | SpotOpened() => "opened"
    | SpotTicked() => "ticked"
    | SpotImageMenu() => "image_menu"
    | SpotNothing() => "nothing"

(* The status byte of the task on the third row of SPOT_TASKS. *)
macdef SPOT_TASKS = "- [ ] a\n  - [ ] b\n    - [ ] c\n"
macdef SPOT_TASK_MARK = 25
macdef SPOT_TASK_MARK_END = 26

fun selftest_spot_ticked(ts: !Tabs): bool =
    case+ ts of
    | TNil() => false
    | TCons(doc, _, _, _, _) =>
        case+ doc_byte_in(doc, SPOT_TASK_MARK, SPOT_TASK_MARK_END) of
        | @{found = true, at = b} => ieq(b, CHAR_LOWER_X)
        | @{found = false, at = _} => false

fun spot_menu_is_image(m: MenuKind): bool =
    case+ m of
    | MenuImage() => true
    | MenuNone() => false
    | MenuText() => false
    | MenuFileTree() => false

fun selftest_spot_seen(a: !App, own: !Buf): SpotSeen = let
    val stayed = selftest_click_opened(a, own)
in
    case+ a of
    | @APP(s) => let
            val ticked = selftest_spot_ticked(s.tabs)
            val menu = spot_menu_is_image(s.menu)
            prval () = fold@(a)
        in
            if not(stayed) then
                SpotOpened
            else if ticked then
                SpotTicked
            else if menu then
                SpotImageMenu
            else
                SpotNothing
        end
end

(* Three frames lay the note out, then the presses. *)
fun selftest_spot_run(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    first: Option_vt(SpotPress),
    last: SpotPress
): void = let
    val () = selftest_peek_frames(pf | a, f, r, 3)
in
    case+ first of
    | ~Some_vt(p) => let
            val () = selftest_spot_press(pf | a, f, r, p)
        in
            selftest_spot_press(pf | a, f, r, last)
        end
    | ~None_vt() => selftest_spot_press(pf | a, f, r, last)
end

(* The note text, pressed at first (when there is one) and then at last, does want. *)
fun selftest_spot_case(
    pf: !Ingress | r: !Rend,
    root: string,
    label: string,
    name: string,
    mode: ViewMode,
    text: string,
    first: Option_vt(SpotPress),
    last: SpotPress,
    want: string
): bool = let
    val () = selftest_peek_text(pf | root, name, text)
    val vault = selftest_fixture_path(root, "click-vault")
    val own = selftest_fixture_path(root, name)
    val source = selftest_fixture_path(root, name)
    val state = selftest_app_make(pf | vault, app_tabs_open(pf | TNil(), source), mode)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    var app = APP(state)
    val () = selftest_spot_run(pf | app, f, r, first, last)
    val seen = spot_seen_name(selftest_spot_seen(app, own))
    val ok = ieq(c_strcmp(seen, want), 0)
    (* saving the note again removes the unsaved copy a tick left *)
    val () = selftest_peek_text(pf | root, name, text)
    val () = println!("event=point_press case=", label, " did=", seen, " ok=", ok)
    val () = buf_free(own)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    native andalso ok
end

fun selftest_point_press(pf: !Ingress | r: !Rend, root: string): bool = let
    val () = selftest_peek_text(pf | root, "click-vault/uzun.md", "# Uzun\n\nbir\n\niki\n\nüç\n")
    val () = selftest_peek_bitmap(pf | root, "click-vault/resim.bmp", 100, 60)
    val embed_read_on = selftest_spot_case(
        pf | r,
        root,
        "embed_read_on",
        "click-vault/n1.md",
        ViewRead,
        "![[uzun]]\n\nson\n",
        None_vt(),
        @{btn = BtnLeft, x = 300, row = 1},
        "opened"
    )
    val embed_read_beside = selftest_spot_case(
        pf | r,
        root,
        "embed_read_beside",
        "click-vault/n2.md",
        ViewRead,
        "![[uzun]]\n\nson\n",
        None_vt(),
        @{btn = BtnLeft, x = 80, row = 1},
        "nothing"
    )
    val embed_edit_on = selftest_spot_case(
        pf | r,
        root,
        "embed_edit_on",
        "click-vault/n3.md",
        ViewEdit,
        "![[uzun]]\n\nson\n",
        None_vt(),
        @{btn = BtnLeft, x = 300, row = 1},
        "opened"
    )
    val embed_edit_beside = selftest_spot_case(
        pf | r,
        root,
        "embed_edit_beside",
        "click-vault/n4.md",
        ViewEdit,
        "![[uzun]]\n\nson\n",
        None_vt(),
        @{btn = BtnLeft, x = 80, row = 1},
        "nothing"
    )
    val embed_source_gap = selftest_spot_case(
        pf | r,
        root,
        "embed_source_gap",
        "click-vault/n5.md",
        ViewEdit,
        "![[uzun]]\n\nson\n",
        Some_vt(@{btn = BtnLeft, x = 80, row = 1}),
        @{btn = BtnLeft, x = 300, row = 2},
        "nothing"
    )
    val link_edit_on = selftest_spot_case(
        pf | r,
        root,
        "link_edit_on",
        "click-vault/n6.md",
        ViewEdit,
        "[[din/okunuş/dad]] son\n",
        None_vt(),
        @{btn = BtnLeft, x = 120, row = 0},
        "opened"
    )
    val link_edit_beside = selftest_spot_case(
        pf | r,
        root,
        "link_edit_beside",
        "click-vault/n7.md",
        ViewEdit,
        "[[din/okunuş/dad]] son\n",
        None_vt(),
        @{btn = BtnLeft, x = 80, row = 0},
        "nothing"
    )
    val task_nested_on = selftest_spot_case(
        pf | r,
        root,
        "task_nested_on",
        "click-vault/n8.md",
        ViewRead,
        SPOT_TASKS,
        None_vt(),
        @{btn = BtnLeft, x = 152, row = 2},
        "ticked"
    )
    val task_nested_beside = selftest_spot_case(
        pf | r,
        root,
        "task_nested_beside",
        "click-vault/n9.md",
        ViewRead,
        SPOT_TASKS,
        None_vt(),
        @{btn = BtnLeft, x = 110, row = 2},
        "nothing"
    )
    val image_menu_on = selftest_spot_case(
        pf | r,
        root,
        "image_menu_on",
        "click-vault/n10.md",
        ViewEdit,
        "![[resim.bmp]]\n\nson\n",
        None_vt(),
        @{btn = BtnRight, x = 120, row = 1},
        "image_menu"
    )
    val image_menu_beside = selftest_spot_case(
        pf | r,
        root,
        "image_menu_beside",
        "click-vault/n11.md",
        ViewEdit,
        "![[resim.bmp]]\n\nson\n",
        None_vt(),
        @{btn = BtnRight, x = 400, row = 1},
        "nothing"
    )
    val image_menu_after_left = selftest_spot_case(
        pf | r,
        root,
        "image_menu_after_left",
        "click-vault/n12.md",
        ViewEdit,
        "![[resim.bmp]]\n\nson\n",
        Some_vt(@{btn = BtnLeft, x = 120, row = 1}),
        @{btn = BtnRight, x = 400, row = 0},
        "nothing"
    )
in
    embed_read_on
        andalso embed_read_beside
        andalso embed_edit_on
        andalso embed_edit_beside
        andalso embed_source_gap
        andalso link_edit_on
        andalso link_edit_beside
        andalso task_nested_on
        andalso task_nested_beside
        andalso image_menu_on
        andalso image_menu_beside
        andalso image_menu_after_left
end

fun selftest_reading_click(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    val () = selftest_click_vault(pf | root)
    val plain = selftest_click_case(
        pf | r,
        root,
        "relative_path",
        "click-vault/p1.md",
        "[d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val suffixed = selftest_click_case(
        pf | r,
        root,
        "md_suffix",
        "click-vault/p2.md",
        "[d](din/okunuş/dad.md)\n",
        "din/okunuş/dad.md",
        "click-vault/din/okunuş/dad.md"
    )
    val wiki = selftest_click_case(
        pf | r,
        root,
        "wiki_path",
        "click-vault/p4.md",
        "[[din/okunuş/dad]]\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x0 = selftest_click_case(
        pf | r,
        root,
        "prefix_text",
        "click-vault/q0.md",
        "Bkz. [d](din/okunuş/dad) son\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x1 = selftest_click_case(
        pf | r,
        root,
        "list",
        "click-vault/q1.md",
        "- [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x2 = selftest_click_case(
        pf | r,
        root,
        "quote",
        "click-vault/q2.md",
        "> [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x3 = selftest_click_case(
        pf | r,
        root,
        "heading",
        "click-vault/q3.md",
        "# [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x4 = selftest_click_case(
        pf | r,
        root,
        "bold_before",
        "click-vault/q4.md",
        "**kalın** [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x5 = selftest_click_case(
        pf | r,
        root,
        "code_before",
        "click-vault/q5.md",
        "`kod` [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x6 = selftest_click_case(
        pf | r,
        root,
        "long_text",
        "click-vault/q6.md",
        "[din okunuş dad](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x7 = selftest_click_case(
        pf | r,
        root,
        "ordered",
        "click-vault/q7.md",
        "1. [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val y1 = selftest_click_case(
        pf | r,
        root,
        "after_link",
        "click-vault/r1.md",
        "[a](https://example.com) ve [b](din/okunuş/dad) bitti\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val y2 = selftest_click_case(
        pf | r,
        root,
        "after_bold_wrapped",
        "click-vault/r2.md",
        "**bir** *iki* `üç` ~~dört~~ [x](https://example.com) [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val letters = selftest_click_letters(pf | r, root)
    val points = selftest_point_press(pf | r, root)
    val missing = selftest_click_case(
        pf | r,
        root,
        "missing_target",
        "click-vault/m0.md",
        "[d](din/okunuş/yok)\n",
        "din/okunuş/yok",
        "click-vault/din/okunuş/yok.md"
    )
in
    if plain
        andalso missing
        andalso suffixed
        andalso wiki
        andalso x0
        andalso x1
        andalso x2
        andalso x3
        andalso x4
        andalso x5
        andalso x6
        andalso x7
        andalso y1
        andalso y2
        andalso letters
        andalso points
    then
        1
    else
        0
end
