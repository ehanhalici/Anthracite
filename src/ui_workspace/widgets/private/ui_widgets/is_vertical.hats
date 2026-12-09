staload "data_font/text/font_text_draw.sats"

implement is_vertical(a) =
    case+ a of
    | Vertical() => true
    | Horizontal() => false

macdef SHADOW_ALPHA_OUTER = 15
macdef SHADOW_ALPHA_MID = 30
macdef SHADOW_ALPHA_INNER = 50

macdef SCROLLBAR_MIN_THUMB = 18

macdef PANE_HEADER_HEIGHT = 28

macdef LOADING_MODAL_WIDTH = 380
macdef LOADING_MODAL_HEIGHT = 140
macdef LOADING_TRACK_HEIGHT = 8
macdef LOADING_MARGIN = 20
macdef LOADING_TRACK_Y_OFFSET = 54
macdef LOADING_STATUS_Y_OFFSET = 76

implement ui_draw_border(r, x, y, w, h, th, col) =
    if ile(th, 0) orelse ile(w, 0) orelse ile(h, 0) then
        ()
    else let
        val () = rend_rect(r, x, y, w, th, col)
        val () = rend_rect(r, x, iadd(y, isub(h, th)), w, th, col)
        val side_h = isub(h, imul(th, 2))
        val () =
            if igt(side_h, 0) then
                rend_rect(r, x, iadd(y, th), th, side_h, col)
            else
                ()
        val () =
            if igt(side_h, 0) then
                rend_rect(r, iadd(x, isub(w, th)), iadd(y, th), th, side_h, col)
            else
                ()
    in
    end

implement ui_draw_shadow(r, x, y, w, h, rad) = let
    val soft = imax(8, imul(rad, 2))
    val tr = col_clear()
    val () = rend_rrect_ex(
        r,
        x,
        iadd(y, 4),
        w,
        h,
        rad,
        rad,
        rad,
        rad,
        col_shadow_strong(),
        col_shadow_strong(),
        0,
        tr,
        soft
    )
    val () = rend_rrect_ex(
        r,
        x,
        iadd(y, 1),
        w,
        h,
        rad,
        rad,
        rad,
        rad,
        col_shadow_soft(),
        col_shadow_soft(),
        0,
        tr,
        imax(4, rad)
    )
in
end

(* The strokes of an icon are drawn by a loop that counts the strokes left, m, down from the count n:
   stroke n - m is drawn while m > 0. Both n - m and m - 1 are differences of naturals, which need no
   range bound, and no int is taken back from its type: a loop starts only where its count n is a
   natural. *)

(* The arrowheads: stroke i is sz - 2i long, and 2 * n <= sz keeps every stroke at least 2 long. *)
fun arrow_right_m{s,n:int | 0 <= n; 2 * n <= s}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
): void =
    if m > 0 then let
        val i = n - m
        val h: [k:int | k >= 2] int(k) = sz - i - i
        val () = rend_rect(r, iadd(x, i), iadd(y, i), 1, h, col)
    in
        arrow_right_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun chevron_right_m{s,n:int | 0 <= n; 2 * n <= s}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
): void =
    if m > 0 then let
        val i = n - m
        val t = if ige(sz, 12) then 2 else 1
        val cx = iadd(x, iadd(sz / 4, i))
        val () = rend_rect(r, cx, iadd(y, i), t, t, col)
        val () = rend_rect(r, cx, isub(iadd(y, sz), iadd(i, t)), t, t, col)
    in
        chevron_right_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun chevron_down_m{s,n:int | 0 <= n; 2 * n <= s}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
): void =
    if m > 0 then let
        val i = n - m
        val t = if ige(sz, 12) then 2 else 1
        val cy = iadd(y, iadd(sz / 4, i))
        val () = rend_rect(r, iadd(x, i), cy, t, t, col)
        val () = rend_rect(r, isub(iadd(x, sz), iadd(i, t)), cy, t, t, col)
    in
        chevron_down_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun arrow_down_m{s,n:int | 0 <= n; 2 * n <= s}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
): void =
    if m > 0 then let
        val i = n - m
        val w: [k:int | k >= 2] int(k) = sz - i - i
        val () = rend_rect(r, iadd(x, i), iadd(y, i), w, 1, col)
    in
        arrow_down_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun arrow_left_m{s,n:int | 0 <= n; 2 * n <= s}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
): void =
    if m > 0 then let
        val i = n - m
        val h: [k:int | k >= 2] int(k) = sz - i - i
        val () = rend_rect(r, isub(iadd(x, n), n - (m - 1)), iadd(y, i), 1, h, col)
    in
        arrow_left_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun chevron_left_m{s,n:int | 0 <= n; 2 * n <= s}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
): void =
    if m > 0 then let
        val i = n - m
        val px = isub(iadd(x, n), n - (m - 1))
        val () = rend_rect(r, px, iadd(y, i), 2, 2, col)
        val () = rend_rect(r, px, isub(iadd(y, sz), iadd(i, 2)), 2, 2, col)
    in
        chevron_left_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun arrow_up_m{s,n:int | 0 <= n; 2 * n <= s}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
): void =
    if m > 0 then let
        val i = n - m
        val w: [k:int | k >= 2] int(k) = sz - i - i
        val () = rend_rect(r, iadd(x, i), isub(iadd(y, sz), i), w, 1, col)
    in
        arrow_up_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

(* A size below 0 draws nothing; the half-size count is the number of strokes. *)
fun draw_arrow_right{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void =
    if sz >= 8 then let
        val n = sz / 2
    in
        chevron_right_m(r, x, y, sz, col, n, n)
    end else if sz >= 0 then let
        val n = sz / 2
    in
        arrow_right_m(r, x, y, sz, col, n, n)
    end else
        ()

fun draw_arrow_down{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void =
    if sz >= 8 then let
        val n = sz / 2
    in
        chevron_down_m(r, x, y, sz, col, n, n)
    end else if sz >= 0 then let
        val n = sz / 2
    in
        arrow_down_m(r, x, y, sz, col, n, n)
    end else
        ()

fun draw_arrow_left{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void =
    if sz >= 12 then let
        val n = sz / 2
    in
        chevron_left_m(r, x, y, sz, col, n, n)
    end else if sz >= 0 then let
        val n = sz / 2
    in
        arrow_left_m(r, x, y, sz, col, n, n)
    end else
        ()

fun draw_arrow_up{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void =
    if sz >= 0 then let
        val n = sz / 2
    in
        arrow_up_m(r, x, y, sz, col, n, n)
    end else
        ()

fun draw_check{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val h2 = arith_div(sz, 2)
    val () = rend_rect(r, iadd(x, 1), iadd(y, h2), 2, arith_div(sz, 3), col)
    val () = rend_rect(r, iadd(x, 3), iadd(y, iadd(h2, 2)), 2, arith_div(sz, 3), col)
    val () = rend_rect(r, iadd(x, 5), iadd(y, arith_div(sz, 3)), 2, h2, col)
    val () = rend_rect(r, iadd(x, 7), iadd(y, arith_div(sz, 5)), 2, h2, col)
in
end

(* Both diagonals of the sz by sz square, sz strokes each; a size below 0 draws nothing. *)
fun close_icon_m{s:nat}{m:nat | m <= s} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    sz: int(s),
    col: uint,
    m: int(m)
): void =
    if m > 0 then let
        val i = sz - m
        val ry = m - 1
        val () = rend_rect(r, iadd(x, i), iadd(y, i), 1, 1, col)
        val () = rend_rect(r, iadd(x, ry), iadd(y, i), 1, 1, col)
    in
        close_icon_m(r, x, y, sz, col, m - 1)
    end else
        ()

fun draw_close_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void =
    if sz >= 0 then
        close_icon_m(r, x, y, sz, col, sz)
    else
        ()

fun draw_folder_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val tab_w = arith_div(sz, 2)
    val () = rend_rect(r, x, y, tab_w, 2, col)
    val () = rend_rect(r, x, iadd(y, 2), sz, isub(sz, 2), col)
    val () = rend_rect(r, iadd(x, 2), iadd(y, 4), isub(sz, 4), isub(sz, 6), col_bg())
in
end

fun draw_file_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val () = rend_rect(r, iadd(x, 1), y, isub(sz, 2), sz, col)
    val () = rend_rect(r, iadd(x, 3), iadd(y, 3), isub(sz, 6), 1, col_bg())
    val () = rend_rect(r, iadd(x, 3), iadd(y, 6), isub(sz, 6), 1, col_bg())
    val () = rend_rect(r, iadd(x, 3), iadd(y, 9), isub(sz, 6), 1, col_bg())
in
end

fun diag_stroke_m{n:nat}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    n: int(n),
    m: int(m),
    col: uint
): void =
    if m > 0 then let
        val i = n - m
        val () = rend_rect(r, iadd(x, i), iadd(y, i), 2, 2, col)
    in
        diag_stroke_m(r, x, y, n, m - 1, col)
    end else
        ()

fun diag_stroke_run{n:nat}(r: !Rend, x: int, y: int, n: int(n), col: uint): void =
    diag_stroke_m(r, x, y, n, n, col)

fun draw_search_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val ring = imax(6, isub(sz, 3))
    val rad = idiv(ring, 2)
    val tr = col_clear()
    val () = rend_rrect_ex(r, x, y, ring, ring, rad, rad, rad, rad, tr, tr, 1, col, 1)
    val hx = iadd(x, isub(ring, 2))
    val hy = iadd(y, isub(ring, 2))
in
    diag_stroke_run(r, hx, hy, 4, col)
end

fun draw_settings_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val () = rend_rect(r, x, iadd(y, 2), sz, 1, col)
    val () = rend_rect(r, iadd(x, 3), iadd(y, 1), 2, 3, col)
    val () = rend_rect(r, x, iadd(y, arith_div(sz, 2)), sz, 1, col)
    val () = rend_rect(r, iadd(x, isub(sz, 5)), isub(iadd(y, arith_div(sz, 2)), 1), 2, 3, col)
    val () = rend_rect(r, x, isub(iadd(y, sz), 3), sz, 1, col)
    val () = rend_rect(r, iadd(x, 2), isub(iadd(y, sz), 4), 2, 3, col)
in
end

fun draw_plus_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val mid = arith_div(sz, 2)
    val () = rend_rect(r, iadd(x, mid), y, 1, sz, col)
    val () = rend_rect(r, x, iadd(y, mid), sz, 1, col)
in
end

fun draw_split_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val tr = col_clear()
    val () = rend_rrect_ex(r, x, y, sz, sz, 2, 2, 2, 2, tr, tr, 1, col, 1)
    val () = rend_rect(r, iadd(x, arith_div(sz, 2)), iadd(y, 1), 1, isub(sz, 2), col)
in
end

fun draw_sidebar_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val tr = col_clear()
    val h = imax(6, isub(sz, 2))
    val div_x = iadd(x, imax(4, arith_div(sz, 3)))
    val () = rend_rrect_ex(r, x, iadd(y, 1), sz, h, 3, 3, 3, 3, tr, tr, 1, col, 1)
    val () = rend_rect(r, div_x, iadd(y, 2), 1, isub(h, 2), col)
    val () = rend_rect(r, iadd(x, 2), iadd(y, 5), imax(1, isub(div_x, iadd(x, 3))), 1, col)
in
    rend_rect(r, iadd(x, 2), iadd(y, 8), imax(1, isub(div_x, iadd(x, 3))), 1, col)
end

fun pencil_stroke_m{n:nat}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    n: int(n),
    m: int(m),
    col: uint
): void =
    if m > 0 then let
        val i = n - m
        val () = rend_rect(r, iadd(x, i), isub(y, i), 2, 2, col)
    in
        pencil_stroke_m(r, x, y, n, m - 1, col)
    end else
        ()

fun pencil_stroke_run{n:nat}(r: !Rend, x: int, y: int, n: int(n), col: uint): void =
    pencil_stroke_m(r, x, y, n, n, col)

(* The pencil strokes: sz - 5, at least 4. *)
fun pencil_steps{s:int}(sz: int(s)): [k:int | k >= 4] int(k) = if sz >= 9 then sz - 5 else 4

fun draw_edit_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val tr = col_clear()
    val steps = pencil_steps(sz)
    val () = rend_rrect_ex(r, x, y, sz, sz, 3, 3, 3, 3, tr, tr, 1, col, 1)
    val () = pencil_stroke_run(r, iadd(x, 3), isub(iadd(y, sz), 5), steps, col)
in
    rend_rect(r, iadd(x, 2), isub(iadd(y, sz), 3), 2, 1, col)
end

fun draw_eye_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val tr = col_clear()
    val eh = imax(6, arith_div(sz, 2))
    val ey = iadd(y, idiv(isub(sz, eh), 2))
    val rad = idiv(eh, 2)
    val () = rend_rrect_ex(r, x, ey, sz, eh, rad, rad, rad, rad, tr, tr, 1, col, 1)
    val pr = imax(2, idiv(eh, 4))
    val psz = imul(pr, 2)
in
    rend_rrect(
        r,
        iadd(x, idiv(isub(sz, psz), 2)),
        iadd(y, idiv(isub(sz, psz), 2)),
        psz,
        psz,
        pr,
        col
    )
end

(* An outlined folder with a plus inside: it sits on any background. *)
fun draw_new_folder_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val tr = col_clear()
    val body_y = iadd(y, 2)
    val body_h = imax(6, isub(sz, 3))
    val mid_x = iadd(x, arith_div(sz, 2))
    val mid_y = iadd(body_y, idiv(body_h, 2))
    val () = rend_rect(r, iadd(x, 1), y, arith_div(sz, 3), 2, col)
    val () = rend_rrect_ex(r, x, body_y, sz, body_h, 2, 2, 2, 2, tr, tr, 1, col, 1)
    val () = rend_rect(r, isub(mid_x, 3), mid_y, 7, 1, col)
in
    rend_rect(r, mid_x, isub(mid_y, 3), 1, 7, col)
end

(* An upward arrow beside three lines of growing length. *)
fun draw_sort_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val ax = iadd(x, 3)
    val lx = iadd(x, 8)
    val room = imax(4, isub(sz, 8))
    val () = rend_rect(r, ax, iadd(y, 1), 1, isub(sz, 2), col)
    val () = rend_rect(r, isub(ax, 1), iadd(y, 2), 3, 1, col)
    val () = rend_rect(r, isub(ax, 2), iadd(y, 3), 5, 1, col)
    val () = rend_rect(r, lx, iadd(y, 2), idiv(room, 3), 1, col)
    val () = rend_rect(r, lx, iadd(y, arith_div(sz, 2)), idiv(imul(room, 2), 3), 1, col)
in
    rend_rect(r, lx, isub(iadd(y, sz), 3), room, 1, col)
end

(* A thin tick, two strokes: down to the right, then up to the right (the menu mark). *)
(* The short stroke of the tick: a third of the size, at least 3. *)
fun stroke_short(third: I32): [k:int | k >= 3] int(k) = if third > 3 then third else 3

fun draw_tick_icon{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void = let
    val third = arith_div(sz, 3)
    val short = stroke_short(third)
    val foot_x = iadd(x, short)
    val foot_y = isub(iadd(y, sz), 3)
    val () = diag_stroke_run(r, x, isub(foot_y, short), short, col)
in
    if sz >= short then
        pencil_stroke_run(r, foot_x, foot_y, sz - short, col)
    else
        ()
end

fun draw_chevron_thin_r{s:int}(r: !Rend, x: int, y: int, sz: int(s), col: uint): void =
    if sz >= 0 then let
        val n = sz / 2
    in
        chevron_right_m(r, x, y, sz, col, n, n)
    end else
        ()

(* The icon size enters the indexed drawing code here, once; each icon tests what it relies on. *)
implement ui_draw_icon(f, r, icon, x, y, size, col) = let
    val sz = airlock_int(size)
in
    if ieq(icon, UI_ICON_RIGHT_ARROW) then
        draw_arrow_right(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_DOWN_ARROW) then
        draw_arrow_down(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_LEFT_ARROW) then
        draw_arrow_left(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_UP_ARROW) then
        draw_arrow_up(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_CHECK) then
        draw_check(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_CHECK_EMPTY) then
        ui_draw_border(r, x, y, sz, sz, 1, col)
    else if ieq(icon, UI_ICON_CLOSE) then
        draw_close_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_FOLDER) then
        draw_folder_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_FILE) then
        draw_file_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_SEARCH) then
        draw_search_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_SETTINGS) then
        draw_settings_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_PLUS) then
        draw_plus_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_SPLIT) then
        draw_split_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_SIDEBAR) then
        draw_sidebar_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_EDIT) then
        draw_edit_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_EYE) then
        draw_eye_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_CHEVRON_RIGHT) then
        draw_chevron_thin_r(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_NEW_FOLDER) then
        draw_new_folder_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_SORT) then
        draw_sort_icon(r, x, y, sz, col)
    else if ieq(icon, UI_ICON_TICK) then
        draw_tick_icon(r, x, y, sz, col)
    else
        ()
end

implement ui_divider(r, x, y, len, is_vert) =
    if is_vertical(is_vert) then
        rend_rect(r, x, y, 1, len, col_line())
    else
        rend_rect(r, x, y, len, 1, col_line())

implement ui_badge(f, r, x, y, s, bg_col, text_col) = let
    val n = c_strlen(s)
    val tw = font_width(f, r, c_str_ptr(s), n)
    val bw = arith_add(tw, 14)
    val bh = font_line_h(f) + 2
    val rad = arith_ndiv(bh, 2)
    val () = rend_rrect_ex(r, x, y, bw, bh, rad, rad, rad, rad, bg_col, bg_col, 1, col_line(), 1)
    val () = draw_s(f, r, iadd(x, 7), iadd(y, 1), s, text_col)
in
end
