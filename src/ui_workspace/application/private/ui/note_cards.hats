(* ---- The cards of the open notes ----

   In a narrow window (narrow.hats) they stand two in a row over the whole window, each with the beginning of its note. *)

#define CARD_GAP 12
#define CARD_H 164
#define CARD_PITCH 176
(* The room at the top where the button that closes the note is. *)
#define CARD_NAME_H 44
#define CARD_PAD 10
(* So many bytes of its note at most does a card show. *)
#define CARD_BYTES 1000

fun list_toggle(s: &App_record >> _): void = let
    val () = s.list_at := 0
    val () = s.editor_focused := Off
in
    s.list_open := (if is_on(s.list_open) then Off else On)
end

(* A window narrower than its gaps has cards one pixel wide. *)
fun card_width(w: PxPos): [v:pos | 2 * v + 36 <= PX_MAX] int(v) =
    max(1, max(0, w - 3 * CARD_GAP) / 2)

(* The cards go up as far as shows the last row of them. *)
fun list_scroll(s: &App_record >> _, by: WheelStep): void = let
    val count = min(TABS_MAX, tabs_len(s.tabs))
    val rows = (count + 1) / 2
    val tall = rows * CARD_PITCH + CARD_GAP
    val most = max(0, min(PX_MAX_VALUE, arith_sub(tall, max(0, arith_sub(s.last_h, s.tb_h)))))
in
    s.list_at := max(0, min(most, arith_add(s.list_at, by)))
end

(* What lies under a finger there. *)
datavtype CardHit =
    | CardNote of TabCount
    | CardClose of TabCount
    | CardNew
    | CardsShut
    | CardNothing

fun card_under(s: &App_record, x: Px, y: Px): CardHit = let
    val w = s.last_w
    val below = arith_sub(arith_add(arith_sub(y, s.tb_h), s.list_at), CARD_GAP)
    val one = card_width(w)
    val right = x >= arith_ndiv(w, 2)
    val left_x = (if right then one + 2 * CARD_GAP else CARD_GAP): PxNat
    val in_x = arith_sub(x, left_x)
in
    if below < 0 then
        CardNothing()
    else let
        val row = arith_ndiv(below, CARD_PITCH)
        val in_y = arith_nmod(below, CARD_PITCH)
        val i = arith_add(arith_mul(min(TABS_MAX, row), 2), (if right then 1 else 0): natLt(2))
    in
        if i >= tabs_len(s.tabs) then
            CardNothing()
        else if i > TABS_MAX then
            CardNothing()
        else if in_y >= CARD_H orelse in_x < 0 orelse in_x >= one then
            CardNothing()
        else if in_y < CARD_NAME_H andalso in_x >= one - UI_TOUCH_SIZE then
            CardClose(i)
        else
            CardNote(i)
    end
end

fun card_at(s: &App_record, x: Px, y: Px): CardHit =
    if y >= s.tb_h then
        card_under(s, x, y)
    else if x < UI_TOUCH_SIZE then
        CardsShut()
    else if x >= arith_sub(s.last_w, UI_TOUCH_SIZE) then
        CardNew()
    else
        CardNothing()

(* The lines of a card's name from st on, at most left of them: whole, but for the last there is room for, which ends with
   "…" when more would follow. first: the room beside the button that closes the note; the lines after it are w wide. How
   many lines there are then, and lines with them. *)
fun card_name_lines
    {k,l:nat | k + l <= CARD_NAME_LINES}
    {n,s:nat | s <= n; n <= SZ_MAX}
    {m:nat}
    .<k>.
(
    left: int(k),
    done: int(l),
    cuts: !WrapTablesOf(n),
    f: !Font,
    r: !Rend,
    name: !Buf,
    st: int(s),
    n: int(n),
    first: PxPos,
    w: PxPos,
    seg: &Buf >> _,
    lines: CardLines(m)
): @(natLte(CARD_NAME_LINES), [q:nat] CardLines(q)) =
    if left = 0 then
        @(done, lines)
    else if st >= n then
        @(done, lines)
    else let
        val en = name_line_end(cuts, name, st, n, first)
        val over = left = 1 andalso en < n
        val () =
            if over then let
                val () = buffer_clear(seg)
                val () = buffer_append_string(seg, "…")
                val mark_n = buf_len(seg)
                val mark = font_width_buf(f, r, seg, mark_n)
                val cut = name_line_end(cuts, name, st, n, max(1, first - mark))
                val () = text_slice(name, st, cut, seg)
            in
                buffer_append_string(seg, "…")
            end else
                text_slice(name, st, en, seg)
        val seg_n = buf_len(seg)
    in
        case+ font_text_row_plan(f, seg, seg_n) of
        (* a line that cannot be shaped is left out *)
        | ~FontSpanRejected(_) =>
            card_name_lines(left - 1, done + 1, cuts, f, r, name, en, n, w, w, seg, lines)
        | ~FontSpanAccepted(plan) => let
                val more = CardLinesCons(done, plan, lines)
            in
                card_name_lines(left - 1, done + 1, cuts, f, r, name, en, n, w, w, seg, more)
            end
    end

fun card_name_make(f: !Font, r: !Rend, name: !Buf, w: PxPos, seg: &Buf >> _): CardName = let
    val lh = max(1, font_line_h(f))
    val most = min(CARD_NAME_LINES, max(1, arith_ndiv(CARD_H - 2 * CARD_PAD, lh)))
    val n = buf_len(name)
    var copy: Buf = buf_make(max(4, n))
    val () = buffer_append_all(copy, name)
    val kept = copy
    val px = font_get_px(f)
in
    case+ font_text_wrap_metrics(f, name, n) of
    | ~WrapMetricsRefused() => CardNameHeld(kept, w, px, 0, CardLinesNil())
    | ~WrapMetricsReady(n, cuts) =>
        if n <= SZ_MAX_VALUE then let
            val first = max(1, w - 24)
            val @(rows, lines) =
                card_name_lines(most, 0, cuts, f, r, name, 0, n, first, w, seg, CardLinesNil())
            val () = name_cuts_free(cuts)
        in
            CardNameHeld(kept, w, px, rows, lines)
        end else let
            val () = name_cuts_free(cuts)
        in
            CardNameHeld(kept, w, px, 0, CardLinesNil())
        end
end

fun card_name_is(held: !CardName, f: !Font, name: !Buf, w: PxPos): bool =
    case+ held of
    | CardNameNone() => false
    | CardNameHeld(old, old_w, px, _, _) =>
        old_w = w
            andalso px = font_get_px(f)
            andalso buf_len(old) = buf_len(name)
            andalso buffer_equal_from(old, name, 0)

(* The height of rows lines of a name. *)
fun card_rows_h(f: !Font, rows: natLte(CARD_NAME_LINES)): natLte(CARD_NAME_LINES * CARD_H) = let
    val lh = max(0, min(CARD_H, font_line_h(f)))
    val (pf | tall) = arith_mul_bounded{CARD_NAME_LINES,CARD_H}(rows, lh)
    prval () = mul_nat_nat_nat(pf)
in
    tall
end

(* CardUnpainted: the font no longer draws a line as it was made. *)
datatype CardPainted =
    | CardPainted of ()
    | CardUnpainted of ()

(* The lines in the strong face, which is as wide as the plain one; so_far: how those before went. *)
fun card_lines_paint{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    lines: !CardLines(n),
    x: PxNat,
    y: WindowY,
    so_far: CardPainted
): CardPainted =
    case+ lines of
    | CardLinesNil() => so_far
    | CardLinesCons(row, plan, rest) => let
            val paint = PaintGlyphsOf(@{start = 0, finish = 2147483647}, FaceStrong())
            val top = n_i2d(y) + n_i2d(card_rows_h(f, row))
            val done =
                font_span_paint(f, r, plan, paint, n_i2d(x), top + n_i2d(font_asc(f)), col_white())
            val still =
                case+ done of
                | FontRunReady() => so_far
                | FontRunFace() => CardUnpainted()
                | FontRunScale() => CardUnpainted()
                | FontRunOverflow() => CardUnpainted()
                | FontRunRaster() => CardUnpainted()
                | FontRunGraph() => CardUnpainted()
        in
            card_lines_paint(f, r, rest, x, y, still)
        end

fun card_name_paint(f: !Font, r: !Rend, held: !CardName, x: PxNat, y: WindowY): CardPainted =
    case+ held of
    | CardNameNone() => CardUnpainted()
    | CardNameHeld(_, _, _, _, lines) => card_lines_paint(f, r, lines, x, y, CardPainted())

fun card_name_renew(
    f: !Font,
    r: !Rend,
    name: !Buf,
    held: &CardName >> _,
    w: PxPos,
    seg: &Buf >> _
): void = let
    val old = held
    val () = held := card_name_make(f, r, name, w, seg)
in
    card_name_free(old)
end

(* The name of a card, as many lines of it as fit there; they are made once and held. The pixels they take. *)
fun draw_card_head(
    f: !Font,
    r: !Rend,
    name: !Buf,
    held: &CardName >> _,
    x: PxNat,
    y: WindowY,
    w: PxPos,
    seg: &Buf >> _
): natLte(CARD_NAME_LINES * CARD_H) = let
    val () =
        if card_name_is(held, f, name, w) then
            ()
        else
            card_name_renew(f, r, name, held, w, seg)
    val () =
        case+ card_name_paint(f, r, held, x, y) of
        | CardPainted() => ()
        | CardUnpainted() => let
                (* the font was loaded again since *)
                val () = card_name_renew(f, r, name, held, w, seg)
                (* why: lines just made that are refused too stay out *)
                val _ = card_name_paint(f, r, held, x, y)
            in
            end
in
    case+ held of
    | CardNameNone() => 0
    | CardNameHeld(_, _, _, rows, _) => card_rows_h(f, rows)
end

(* Over what a card shows of its note: its ground, thin enough to read through. *)
macdef CARD_VEIL = (0x20202350u: uint)

(* The name comes first, large and whole; its note is read under it, smaller and fainter, where the name leaves room for a
   line. *)
fun draw_card(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    name: &CardName >> _,
    page: &CardPage >> _,
    i: TabCount,
    x: [v:nat | v + CARD_GAP <= PX_MAX] int(v),
    y: PxSum,
    w: PxPos,
    text: &Buf >> _,
    seg: &Buf >> _
): void = let
    val shown = i = s.active
    val edge = if shown then col_accent_hi() else col_line()
    val thick = (if shown then 2 else 1): natLte(2)
    val ground = col_surface()
    val () = rend_rrect_ex(r, x, y, w, CARD_H, 8, 8, 8, 8, ground, ground, thick, edge, 1)
    val () = ui_draw_icon(f, r, UI_ICON_CLOSE, x + w - 26, arith_add(y, 16), 12, col_muted())
    val left = x + 12
    val room = max(1, w - 24)
    val () = font_set_px(f, s.fontpx)
    val () = tabs_get_title(s.tabs, i, text)
    val name_h = draw_card_head(f, r, text, name, left, arith_add(y, CARD_PAD), room, seg)
    val top = CARD_PAD + name_h + 6
    val below = CARD_H - CARD_PAD - top
    (* the largest heading of a note is 7 / 4 of its text, so none of them is larger than the name *)
    val () = font_set_px(f, arith_ndiv(4 * s.fontpx, 7))
in
    if below < font_line_h(f) then
        ()
    else let
        val md = tabs_is_md(s.tabs, i)
        val () = tabs_head(s.tabs, i, CARD_BYTES, text)
        val at = arith_add(y, top)
        val () = draw_card_page(
            f,
            r,
            text,
            md,
            page,
            left,
            at,
            room,
            max(0, below),
            s.vault,
            s.cache,
            s.scratch
        )
    in
        rend_rect(r, left, at, room, max(0, below), CARD_VEIL)
    end
end

vtypedef CardPagesAny = [n:nat] CardPages(n)

(* There is a first page; one that was not there is empty. *)
fun card_pages_begin(pages: &CardPagesAny >> [n:pos] CardPages(n)): void =
    case+ pages of
    | ~CardPagesNil() => pages := CardPagesCons(CardNameNone(), CardPageNone(), CardPagesNil())
    | CardPagesCons(_, _, _) => ()

(* left = the cards still to draw, and pages what the cards from here on showed last; those out of the window are passed
   over. *)
fun draw_cards{n,k:nat | k + n <= TABS_MAX} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    pages: &CardPagesAny >> _,
    i: int(k),
    h: PxPos,
    text: &Buf >> _,
    seg: &Buf >> _
): void =
    if left = 0 then
        ()
    else let
        val above = arith_add(arith_mul(arith_ndiv(i, 2), CARD_PITCH), CARD_GAP)
        val y = arith_sub(arith_add(s.tb_h, above), s.list_at)
        val one = card_width(s.last_w)
        val x = (
            if arith_nmod(i, 2) = 1 then
                one + 2 * CARD_GAP
            else
                CARD_GAP
        ): [v:nat | v + CARD_GAP <= PX_MAX] int(v)
    in
        if y >= h then
            ()
        else let
            val () = card_pages_begin(pages)
            val+ @CardPagesCons(name, page, rest) = pages
            val () =
                if y + CARD_H > s.tb_h then
                    draw_card(f, r, s, name, page, i, x, y, one, text, seg)
                else
                    ()
            val () = draw_cards(left - 1, f, r, s, rest, i + 1, h, text, seg)
            prval () = fold@(pages)
        in
            ()
        end
    end

fun draw_cards_bar(f: !Font, r: !Rend, s: &App_record, w: PxPos, text: &Buf >> _): void = let
    val () = rend_rect(r, 0, 0, w, s.tb_h, col_bar())
    val () = ui_divider(r, 0, arith_sub(s.tb_h, 1), w, Horizontal)
    val () = draw_bar_button(f, r, s, UI_ICON_LEFT_ARROW, 0, false)
    val () = draw_bar_button(f, r, s, UI_ICON_PLUS, arith_sub(w, UI_TOUCH_SIZE), false)
    val () = buffer_clear(text)
    val () = buffer_append_integer(text, tabs_len(s.tabs))
    val () = buffer_append_string(text, " açık not")
    val room = max(1, w - 2 * UI_TOUCH_SIZE)
in
    ui_draw_fitted_buf(f, r, UI_TOUCH_SIZE, 0, room, s.tb_h, 4, 4, Off, text, col_heading())
end

fun draw_note_cards(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, h: PxPos): void =
    if is_off(s.list_open) then let
        val pages = s.card_pages
        val () = s.card_pages := CardPagesNil()
    in
        pending_work_publish(card_pages_free(pages))
    end else let
        val () = list_scroll(s, 0)
        val room = max(0, arith_sub(h, s.tb_h))
        val () = rend_rect(r, 0, s.tb_h, w, room, col_bg())
        var text: Buf = buf_make(512)
        var seg: Buf = buf_make(256)
        val n = tabs_len(s.tabs)
        val (pf_clip | outer) = rend_clip_push(r, 0, s.tb_h, w, room)
        var pages: CardPagesAny = s.card_pages
        val () = s.card_pages := CardPagesNil()
        val () = draw_cards(min(TABS_MAX, n), f, r, s, pages, 0, h, text, seg)
        val none = s.card_pages
        val () = s.card_pages := pages
        val () = pending_work_publish(card_pages_free(none))
        val () = rend_clip_pop(pf_clip | r, outer)
        val () = font_set_px(f, s.fontpx)
        val () = draw_cards_bar(f, r, s, w, text)
        val () = buf_free(seg)
    in
        buf_free(text)
    end
