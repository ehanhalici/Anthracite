(* ---- The cards of the open notes ----

   In a narrow window (narrow.hats) they stand two in a row over the whole window, each with the beginning of its note. *)

#define CARD_GAP 12
#define CARD_H 148
#define CARD_PITCH 160
#define CARD_NAME_H 44
(* What a card shows of its note: so many bytes, on so many lines. *)
#define CARD_BYTES 400
#define CARD_LINES 5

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

(* The lines of text from the byte at on, wrapped in w pixels: at most so many (left), and none that is empty. *)
fun draw_card_lines{n,a:nat | n <= CARD_LINES; a <= CARD_BYTES} .<n,CARD_BYTES-a>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    text: !Buf,
    at: int(a),
    x: PxNat,
    y: WindowY,
    w: PxPos,
    lh: PxNat,
    line: &Buf >> _,
    seg: &Buf >> _
): void = let
    val len = min(CARD_BYTES, buf_len(text))
in
    if left = 0 then
        ()
    else if at >= len then
        ()
    else let
        val found = buf_find_byte(text, at, len, 10)
        val finish = (
            if found < at then
                len
            else if found > len then
                len
            else
                found
        ): [e:int | a <= e; e <= CARD_BYTES] int(e)
        val () = text_slice(text, at, finish, line)
        val rows = (
            if finish > at then
                min(CARD_LINES, merge_draw_text_line(f, r, line, x, y, w, lh, col_muted(), seg))
            else
                0
        ): natLte(CARD_LINES)
        val (pf | tall) = arith_mul_bounded{CARD_LINES,4096}(rows, min(lh, 4096))
        prval () = mul_nat_nat_nat(pf)
        val below = min(PX_MAX_VALUE, arith_add(y, tall))
    in
        if finish >= CARD_BYTES then
            ()
        else
            draw_card_lines(max(0, left - rows), f, r, text, finish + 1, x, below, w, lh, line, seg)
    end
end

(* The name of a card, on a second line when one is too short for it; what is then left out ends with "…". The height it
   takes. *)
fun draw_card_name(
    f: !Font,
    r: !Rend,
    x: [v:nat | v + CARD_GAP <= PX_MAX] int(v),
    y: PxSum,
    w: PxPos,
    name: &Buf >> _,
    rest: &Buf >> _,
    seg: &Buf >> _
): [v:int | CARD_NAME_H <= v; v <= CARD_H - 9] int(v) = let
    val n = buf_len(name)
    val room = max(1, w - UI_TOUCH_SIZE)
    val lh = min(40, font_line_h(f))
in
    if n = 0 then
        CARD_NAME_H
    else if font_width_buf(f, r, name, n) <= room then let
        val () = ui_draw_fitted_buf(f, r, x, y, w, CARD_NAME_H, 12, 36, Off, name, col_heading())
    in
        CARD_NAME_H
    end else let
        val cut = name_tip_line_end(f, r, name, 0, n, room, seg)
        val top = arith_add(y, px_half(CARD_NAME_H - lh))
        val () = draw_buf_range(f, r, name, 0, cut, x + 12, top, col_heading(), seg)
        val () = buffer_clear(rest)
        val () = buffer_append_rest(rest, name, cut)
        val below = arith_add(top, lh)
        val () = ui_draw_fitted_buf(f, r, x, below, w, lh, 12, 12, Off, rest, col_heading())
    in
        CARD_NAME_H + lh
    end
end

fun draw_card(
    f: !Font,
    r: !Rend,
    s: &App_record,
    i: TabCount,
    x: [v:nat | v + CARD_GAP <= PX_MAX] int(v),
    y: PxSum,
    w: PxPos,
    text: &Buf >> _,
    line: &Buf >> _,
    seg: &Buf >> _
): void = let
    val shown = i = s.active
    val edge = if shown then col_accent_hi() else col_line()
    val thick = (if shown then 2 else 1): natLte(2)
    val ground = col_surface()
    val () = rend_rrect_ex(r, x, y, w, CARD_H, 8, 8, 8, 8, ground, ground, thick, edge, 1)
    val () = font_set_px(f, s.fontpx)
    val () = tabs_get_title(s.tabs, i, text)
    val name_h = draw_card_name(f, r, x, y, w, text, line, seg)
    val () = ui_draw_icon(f, r, UI_ICON_CLOSE, x + w - 26, arith_add(y, 16), 12, col_muted())
    val () = font_set_px(f, max(UI_FONT_PX_MIN, s.fontpx - 4))
    val lh = font_line_h(f)
    val () = tabs_head(s.tabs, i, CARD_BYTES, text)
    val top = arith_add(y, name_h)
    val room = max(1, w - 24)
    val (pf_clip | outer) = rend_clip_push(r, x + 12, top, room, CARD_H - name_h - 8)
    val () = draw_card_lines(CARD_LINES, f, r, text, 0, x + 12, top, room, lh, line, seg)
in
    rend_clip_pop(pf_clip | r, outer)
end

(* left = the cards still to draw; those out of the window are passed over. *)
fun draw_cards{n:nat | n <= TABS_MAX} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    i: TabCount,
    h: PxPos,
    text: &Buf >> _,
    line: &Buf >> _,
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
            val () =
                if y + CARD_H > s.tb_h then
                    draw_card(f, r, s, i, x, y, one, text, line, seg)
                else
                    ()
        in
            if i >= TABS_MAX then
                ()
            else
                draw_cards(left - 1, f, r, s, i + 1, h, text, line, seg)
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
    if is_off(s.list_open) then
        ()
    else let
        val () = list_scroll(s, 0)
        val room = max(0, arith_sub(h, s.tb_h))
        val () = rend_rect(r, 0, s.tb_h, w, room, col_bg())
        var text: Buf = buf_make(512)
        var line: Buf = buf_make(512)
        var seg: Buf = buf_make(256)
        val n = tabs_len(s.tabs)
        val (pf_clip | outer) = rend_clip_push(r, 0, s.tb_h, w, room)
        val () = draw_cards(min(TABS_MAX, n), f, r, s, 0, h, text, line, seg)
        val () = rend_clip_pop(pf_clip | r, outer)
        val () = font_set_px(f, s.fontpx)
        val () = draw_cards_bar(f, r, s, w, text)
        val () = buf_free(seg)
        val () = buf_free(line)
    in
        buf_free(text)
    end
