staload "data_font/text/font_text_draw.sats"

implement ui_button(f, r, x, y, w, h, text, is_hover, is_active) = let
    val look = widget_look(is_active, is_hover)
    val bg = look_color(look, col_accent(), col_surface_hi(), col_surface())
    val border =
        if is_on(is_active) then
            col_accent_hi()
        else
            col_line()
    val text_col = look_color(look, col_white(), col_heading(), col_text())
    val () = rend_rrect_ex(r, x, y, w, h, 6, 6, 6, 6, bg, bg, 1, border, 1)
    val () = ui_draw_fitted_text(f, r, x, y, w, h, 8, 8, On, text, text_col)
in
end

implement ui_hover_label(f, r, x, y, w, h, text, is_hover) = let
    val () =
        if is_on(is_hover) then
            rend_rrect(r, x, y, w, h, 5, col_surface())
        else
            ()
    val tcol =
        if is_on(is_hover) then
            col_heading()
        else
            col_text()
in
    ui_draw_fitted_text(f, r, x, y, w, h, 8, 8, Off, text, tcol)
end

implement ui_expander(f, r, x, y, is_expanded, is_hover) = let
    val acol =
        if is_on(is_hover) then
            col_text()
        else
            col_muted()
    val () =
        if is_on(is_expanded) then
            ui_draw_icon(f, r, UI_ICON_DOWN_ARROW, x, y, 8, acol)
        else
            ui_draw_icon(f, r, UI_ICON_RIGHT_ARROW, x, y, 8, acol)
in
end

(* The thumb's width: never wider than its bar, and the whole of a bar of no width. *)
fun scroll_thumb_width{w:int}(w: int(w), wide: Toggle): [t:int | t <= w; t == w || t >= 0] int(t) =
    case+ wide of
    | On() => min(w, UI_SCROLLBAR_DRAW_WIDTH)
    | Off() => min(w, UI_SCROLLBAR_IDLE_WIDTH)

fun scroll_thumb_draw_v(
    r: !Rend,
    x: UiX,
    y: int,
    w: UiLen,
    thumb_off: int,
    thumb_len: int,
    thumb_col: uint,
    wide: Toggle
): void = let
    val tw = scroll_thumb_width(w, wide)
    val tx = x + (w - tw - 2)
    val rad = max(1, arith_div(tw, 2))
in
    rend_rrect(r, tx, iadd(y, thumb_off), tw, thumb_len, rad, thumb_col)
end

(* The thumb's length on a track: vis of total of it. *)
fn thumb_length{t,v:int | SCROLL_SHOWS(t,v)}(
    track: int,
    total: llint(t),
    vis: llint(v)
):<> [l:int | 18 <= l; l <= I32_MAX] int(l) = let
    val room = llint_of_any_int(track)
in
    if room > 0LL then
        max(18, int_of_llint(docpx_scaled(room, vis, total)))
    else
        18
end

(* Two lengths halved together until the longer one is at most 2^31, so that a product with a
   track's length fits: below it they are exact, above it their ratio keeps 30 bits, far finer
   than a pixel of the track. *)
fun halved_pair{s,m:nat | s <= m; 0 < m; m <= DOC_PX_MAX + DOC_PX_MAX} .<m>. (
    s: llint(s),
    m: llint(m)
):<> [a,b:nat | a <= b; 0 < b; b <= SCALE_PART_MAX] @(llint(a), llint(b)) =
    if m <= 2147483648LL then
        @(s, m)
    else
        halved_pair(s / 2LL, m / 2LL)

implement scroll_thumb{t,v}(track, total, vis, scroll) = let
    val len = thumb_length(track, total, vis)
    val free = llint_of_any_int(track) - llint_of_int(len)
    val most = total - vis
    (* clamp: a scroll position above the top or past the end is clipped to [0, most] *)
    val shown = (
        if scroll <= 0LL then
            0LL
        else if scroll < most then
            scroll
        else
            most
    ): [s:nat | s <= t - v] llint(s)
    val @(part, unit) = halved_pair(shown, most)
in
    (* clamp: a pane shorter than the minimum thumb leaves no travel; the thumb then sits at the start *)
    if free > 0LL then
        @{off = int_of_llint(docpx_scaled(free, part, unit)), len = len}
    else
        @{off = 0, len = len}
end

implement scroll_at_thumb{t,v}(track, total, vis, at) = let
    val free = llint_of_any_int(track) - llint_of_int(thumb_length(track, total, vis))
    val most = total - vis
in
    (* clamp: a drag above or below the track keeps the thumb on the track *)
    if at <= 0LL then
        0LL
    else if free <= at then
        (* a track the thumb fills has no travel but the press beside it: one step to the end *)
        most
    else
        docpx_scaled(most, at, free)
end

implement ui_scroll_bar(
    r,
    x,
    y,
    w,
    h,
    is_vert,
    total_len,
    visible_len,
    scroll_pos,
    is_hover,
    is_dragging
) = let
    val active = is_on(is_hover) orelse is_on(is_dragging)
    val vis = llint_of_any_int(visible_len)
    val () =
        if active then
            rend_rrect(r, x, y, w, h, 3, col_press_overlay())
        else
            ()
    val () =
        if vis <= 0LL then
            ()
        else if total_len <= vis then
            ()
        else let
            val thumb =
                scroll_thumb(if is_vertical(is_vert) then h else w, total_len, vis, scroll_pos)
            val thumb_col = look_color(
                widget_look(is_dragging, is_hover),
                col_accent(),
                col_muted(),
                col_scroll_thumb()
            )
            val hth = imax(2, isub(h, 2))
        in
            if is_vertical(is_vert) then
                scroll_thumb_draw_v(r, x, y, w, thumb.off, thumb.len, thumb_col, toggle_of(active))
            else
                rend_rrect(
                    r,
                    iadd(x, thumb.off),
                    iadd(y, 1),
                    thumb.len,
                    hth,
                    idiv(hth, 2),
                    thumb_col
                )
        end
in
end

macdef LINE_EDIT_CARET_WIDTH_PIXELS = 2

fun line_edit_selection(
    f: !Font,
    r: !Rend,
    x: UiIn,
    y: int,
    h: UiLen,
    pad_l: UiPad,
    b: !Buf,
    cursor: int,
    mark: int,
    n: int
): void = let
    val sel_st = imin(cursor, mark)
    val sel_en = imax(cursor, mark)
    val x_st = (
        if igt(sel_st, 0) then
            font_width_buf(f, r, b, sel_st)
        else
            0
    ): PxNat
    val x_en = font_width_buf(f, r, b, imin(sel_en, n))
in
    rect_at(r, x, y, pad_l + x_st, 3, x_en - x_st, max(1, h - 6), col_sel())
end

(* How far the caret is from the start of the text, in pixels. *)
fun line_edit_caret_offset(f: !Font, r: !Rend, b: !Buf, cursor: int, n: int): PxNat = let
    val cur_clamped = imin(cursor, n)
in
    if igt(cur_clamped, 0) then
        font_width_buf(f, r, b, cur_clamped)
    else
        0
end

(* How far left the text is drawn so the caret stays in a view of view_w pixels: nothing while
   the caret fits, else the caret sits at the right edge of the view. *)
fun line_edit_scroll(caret_x: PxNat, view_w: UiLenPos): PxSumNat = let
    val room = view_w - LINE_EDIT_CARET_WIDTH_PIXELS
in
    if caret_x > room then caret_x - room else 0
end

fun line_edit_draw_box(
    f: !Font,
    r: !Rend,
    x: UiX,
    y: int,
    w: UiLen,
    h: UiLen,
    pad_l: UiPad,
    b: !Buf,
    cursor: int,
    mark: int,
    is_focused: Toggle,
    placeholder: string
): void = let
    val n = buf_len(b)
    val ty = centered_from(y, h, font_line_h(f))
    (* clamp: a box narrower than its padding still gets a one-pixel view *)
    val view_w = max(1, w - pad_l - 6)
    val () = rend_clip_push(r, x + pad_l, iadd(y, 2), view_w, max(1, h - 4))
    val caret_x = (
        if is_on(is_focused) then
            line_edit_caret_offset(f, r, b, cursor, n)
        else
            0
    ): PxNat
    (* the text, its selection and the caret move left together when the caret is past the view;
       a box without the focus shows the start of its text *)
    val tx = (
        if is_on(is_focused) then
            x - line_edit_scroll(caret_x, view_w)
        else
            x
    ): UiIn
    val () =
        if ieq(n, 0) andalso is_off(is_focused) then
            draw_s(f, r, x + pad_l, ty, placeholder, col_muted())
        else let
            val () =
                if ine(mark, cursor) andalso igt(n, 0) then
                    line_edit_selection(f, r, tx, y, h, pad_l, b, cursor, mark, n)
                else
                    ()
            (* The drawn width carries no meaning here: the caret is placed from the cursor, not from it. *)
            val () = seen_int(
                if igt(n, 0) then
                    font_draw_buf(f, r, tx + pad_l, ty, b, n, col_text())
                else
                    0
            )
        in
            if is_on(is_focused) then
                rect_at(
                    r,
                    tx,
                    y,
                    pad_l + caret_x,
                    5,
                    LINE_EDIT_CARET_WIDTH_PIXELS,
                    max(2, h - 10),
                    col_caret()
                )
            else
                ()
        end
in
    rend_clip_pop(r)
end

implement ui_line_edit_draw(f, r, x, y, w, h, b, cursor, mark, is_focused, placeholder) = let
    val border =
        if is_on(is_focused) then
            col_accent()
        else
            col_line()
    val () = rend_rrect_ex(r, x, y, w, h, 6, 6, 6, 6, col_bg(), col_bg(), 1, border, 1)
in
    line_edit_draw_box(f, r, x, y, w, h, 8, b, cursor, mark, is_focused, placeholder)
end

implement ui_search_input_draw(f, r, x, y, w, h, b, cursor, mark, is_focused, placeholder) = let
    val border =
        if is_on(is_focused) then
            col_accent()
        else
            col_line()
    val () = rend_rrect_ex(r, x, y, w, h, 7, 7, 7, 7, col_bg(), col_bg(), 1, border, 1)
    val ic =
        if is_on(is_focused) then
            col_accent_hi()
        else
            col_muted()
    val iy = centered_from(y, h, 12)
    val () = ui_draw_icon(f, r, UI_ICON_SEARCH, x + 10, iy, 12, ic)
in
    line_edit_draw_box(f, r, x, y, w, h, 28, b, cursor, mark, is_focused, placeholder)
end

implement ui_pane_begin(r, x, y, w, h, bg_col) = let
    val () = ui_draw_shadow(r, x, y, w, h, 8)
    val () = rend_rrect_ex(r, x, y, w, h, 8, 8, 8, 8, bg_col, bg_col, 1, col_line(), 1)
in
end

implement ui_pane_draw_header(f, r, x, y, w, title, has_close) = let
    val bar_h = PANE_HEADER_HEIGHT
    val () = rend_rect(r, x, y, w, bar_h, col_bar())
    val () = rend_rect(r, x, arith_add(y, bar_h - 1), w, 1, col_line())
    val pr = (if is_on(has_close) then 26 else 10): UiPad
    val () = ui_draw_fitted_text(f, r, x, y, w, bar_h, 10, pr, Off, title, col_heading())
    val ty = centered_from(y, bar_h, font_line_h(f))
    val () =
        if is_on(has_close) then let
            val () = draw_s(f, r, arith_sub(arith_add(x, w), 18), ty, "x", col_muted())
        in
        end else
            ()
in
end

fun menu_bar_button_bg(
    r: !Rend,
    x: Px,
    y: Px,
    w: PxNat,
    h: PxNat,
    is_active: Toggle,
    is_hover: Toggle
): void =
    if is_on(is_active) then let
        val () = rend_rect(r, x, y, w, h, col_side())
        val () = rend_rect(r, x, arith_sub(arith_add(y, h), 2), w, 2, col_accent())
    in
    end else if is_on(is_hover) then let
        val () = rend_rect(r, x, y, w, h, col_bar())
        val () = rend_rect(r, x, arith_sub(arith_add(y, h), 2), w, 2, col_line())
    in
    end else
        ()

implement ui_menu_bar_button(f, r, x, y, w, h, text, is_active, is_hover) = let
    val () = menu_bar_button_bg(r, x, y, w, h, is_active, is_hover)
    val tcol = look_color(widget_look(is_active, is_hover), col_white(), col_heading(), col_text())
in
    ui_draw_fitted_text(f, r, x, y, w, h, 8, 8, On, text, tcol)
end

fun icon_button_frame(r: !Rend, x: Px, y: Px, w: PxNat, h: PxNat, look: WidgetLook): void = let
    val bg = look_color(look, col_side(), col_bar(), col_bg())
    val border = look_color(look, col_accent(), col_line(), col_bg())
    val () = rend_rect(r, x, y, w, h, bg)
    val () =
        case+ look of
        | LookIdle() => ()
        | LookActive() => ui_draw_border(r, x, y, w, h, 1, border)
        | LookHover() => ui_draw_border(r, x, y, w, h, 1, border)
in
end

implement ui_icon_button(f, r, icon, text, x, y, w, h, is_active, is_hover) = let
    val look = widget_look(is_active, is_hover)
    val () = icon_button_frame(r, x, y, w, h, look)
    val icon_col = look_color(look, col_accent_hi(), col_heading(), col_muted())
    val text_col = look_color(look, col_white(), col_heading(), col_text())
    val () =
        if igt(icon, 0) then
            ui_draw_icon(f, r, icon, x + 8, centered_from(y, h, 12), 12, icon_col)
        else
            ()
    val pl = (if igt(icon, 0) then 26 else 8): UiPad
in
    ui_draw_fitted_text(f, r, x, y, w, h, pl, 8, Off, text, text_col)
end

implement ui_icon_only_button(f, r, icon, x, y, sz, is_active, is_hover) = let
    val () =
        if is_on(is_active) then
            rend_rrect(r, x, y, sz, sz, 6, col_accent_soft())
        else if is_on(is_hover) then
            rend_rrect(r, x, y, sz, sz, 6, col_surface())
        else
            ()
    val icol =
        look_color(widget_look(is_active, is_hover), col_accent_hi(), col_heading(), col_muted())
    val isz = max(10, sz / 2)
in
    ui_draw_icon(f, r, icon, centered_at(x, sz, isz), centered_from(y, sz, isz), isz, icol)
end

(* What one half of the segmented pair shows: the active half wins over a hovered one. *)
fun draw_seg_half{x,w:int | UI_BOX(x,w)}(
    f: !Font,
    r: !Rend,
    sx: int(x),
    sy: int,
    sw: int(w),
    sh: UiLen,
    lbl: string,
    look: WidgetLook
): void = let
    val () =
        case+ look of
        | LookActive() => rend_rrect(r, sx, sy, sw, sh, 5, col_surface_hi())
        | LookHover() => rend_rrect(r, sx, sy, sw, sh, 5, col_tab_hover())
        | LookIdle() => ()
    val tc = look_color(look, col_heading(), col_text(), col_muted())
in
    ui_draw_fitted_text(f, r, sx, sy, sw, sh, 6, 6, On, lbl, tc)
end

(* The left half's width in a segmented pair w pixels wide. *)
fun seg_half_width{w:int}(w: int(w)): [v:pos | v == 1 || 2 * v <= w - 6] int(v) =
    (* clamp: a pair too narrow for two halves still draws them one pixel wide *)
    if w >= 8 then (w - 6) / 2 else 1

implement ui_segmented_pair(f, r, x, y, w, h, left_lbl, right_lbl, right_active, hover_idx) = let
    val () = rend_rrect_ex(r, x, y, w, h, 7, 7, 7, 7, col_bg(), col_bg(), 1, col_line(), 1)
    val hw = seg_half_width(w)
    val sh = max(1, h - 6)
    val lx = x + 3
    val rx = lx + hw
    val sy = iadd(y, 3)
    val left_state =
        if is_on(right_active) then (
            if ieq(hover_idx, 0) then
                LookHover()
            else
                LookIdle()
        ) else
            LookActive()
    val right_state =
        if is_on(right_active) then
            LookActive()
        else if ieq(hover_idx, 1) then
            LookHover()
        else
            LookIdle()
    val () = draw_seg_half(f, r, lx, sy, hw, sh, left_lbl, left_state)
in
    draw_seg_half(f, r, rx, sy, max(1, w - 6 - hw), sh, right_lbl, right_state)
end

fun fit_step{c:nat}{i:nat | i < c}(src: !BufN(c), i: int(i)): [k:int | 1 <= k; k <= 4] int(k) = let
    val b = bufn_get(src, i)
in
    if ilt(b, 128) then
        1
    else if ilt(b, 224) then
        2
    else if ilt(b, 240) then
        3
    else
        4
end
