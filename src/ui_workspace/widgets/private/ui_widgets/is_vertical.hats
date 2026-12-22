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

(* A rectangle placed at an offset (dx, dy) from the origin (x, y) of the thing it is part of. *)
fn rect_at(
    r: !Rend,
    x: UiIn,
    y: UiIn,
    dx: UiStep,
    dy: UiStep,
    w: UiLen,
    h: UiLen,
    col: uint
):<1> void = rend_rect(r, x + dx, y + dy, w, h, col)

(* Where a part of the given size starts so that it is centered in room pixels from at: the part
   starts at most half the room on. *)
fn centered_at(at: UiY, room: UiLen, size: UiLen):<1> UiIn = at + px_half(room - size)

implement ui_draw_border(r, x, y, w, h, th, col) =
    if w <= 0 then
        ()
    else if h <= 0 then
        ()
    else let
        val () = rend_rect(r, x, y, w, th, col)
        val () = rend_rect(r, x, y + (h - th), w, th, col)
        val side_h = h - th * 2
    in
        if side_h > 0 then let
            val () = rend_rect(r, x, y + th, th, side_h, col)
        in
            rend_rect(r, (x + w) - th, y + th, th, side_h, col)
        end else
            ()
    end

implement ui_draw_shadow(r, x, y, w, h, rad) = let
    val soft = max(8, rad * 2)
    val tr = col_clear()
    val () = rend_rrect_ex(
        r,
        x,
        y + 4,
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
        y + 1,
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
        max(4, rad)
    )
in
end

(* The strokes of an icon are drawn by a loop that counts the strokes left, m, down from the count n:
   stroke n - m is drawn while m > 0. Every place is an offset from the icon's origin (x, y). *)

(* The arrowheads: stroke i is sz - 2i long, and 2 * n <= sz keeps every stroke at least 2 long. *)
fun arrow_right_m{s,n:int | 0 <= n; 2 * n <= s; s <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
):<1> void =
    if m > 0 then let
        val i = n - m
        val () = rect_at(r, x, y, i, i, 1, sz - i - i, col)
    in
        arrow_right_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

(* The stroke width of a chevron: two pixels from a 12 pixel icon up. *)
fn chevron_width(sz: PxNat):<> [t:int | 1 <= t; t <= 2] int(t) = if sz >= 12 then 2 else 1

fun chevron_right_m{s,n:int | 0 <= n; 2 * n <= s; s <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
):<1> void =
    if m > 0 then let
        val i = n - m
        val t = chevron_width(sz)
        val () = rect_at(r, x, y, sz / 4 + i, i, t, t, col)
        val () = rect_at(r, x, y, sz / 4 + i, sz - i - t, t, t, col)
    in
        chevron_right_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun chevron_down_m{s,n:int | 0 <= n; 2 * n <= s; s <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
):<1> void =
    if m > 0 then let
        val i = n - m
        val t = chevron_width(sz)
        val () = rect_at(r, x, y, i, sz / 4 + i, t, t, col)
        val () = rect_at(r, x, y, sz - i - t, sz / 4 + i, t, t, col)
    in
        chevron_down_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun arrow_down_m{s,n:int | 0 <= n; 2 * n <= s; s <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
):<1> void =
    if m > 0 then let
        val i = n - m
        val () = rect_at(r, x, y, i, i, sz - i - i, 1, col)
    in
        arrow_down_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

(* The strokes of the two left heads go from the right, n - 1, to the left, 0. *)
fun arrow_left_m{s,n:int | 0 <= n; 2 * n <= s; s <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
):<1> void =
    if m > 0 then let
        val i = n - m
        val () = rect_at(r, x, y, m - 1, i, 1, sz - i - i, col)
    in
        arrow_left_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun chevron_left_m{s,n:int | 0 <= n; 2 * n <= s; s <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
):<1> void =
    if m > 0 then let
        val i = n - m
        val () = rect_at(r, x, y, m - 1, i, 2, 2, col)
        val () = rect_at(r, x, y, m - 1, sz - i - 2, 2, 2, col)
    in
        chevron_left_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

fun arrow_up_m{s,n:int | 0 <= n; 2 * n <= s; s <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    sz: int(s),
    col: uint,
    n: int(n),
    m: int(m)
):<1> void =
    if m > 0 then let
        val i = n - m
        val () = rect_at(r, x, y, i, sz - i, sz - i - i, 1, col)
    in
        arrow_up_m(r, x, y, sz, col, n, m - 1)
    end else
        ()

(* The half-size count is the number of strokes. *)
fn draw_arrow_right(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val n = sz / 2
in
    if sz >= 8 then
        chevron_right_m(r, x, y, sz, col, n, n)
    else
        arrow_right_m(r, x, y, sz, col, n, n)
end

fn draw_arrow_down(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val n = sz / 2
in
    if sz >= 8 then
        chevron_down_m(r, x, y, sz, col, n, n)
    else
        arrow_down_m(r, x, y, sz, col, n, n)
end

fn draw_arrow_left(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val n = sz / 2
in
    if sz >= 12 then
        chevron_left_m(r, x, y, sz, col, n, n)
    else
        arrow_left_m(r, x, y, sz, col, n, n)
end

fn draw_arrow_up(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val n = sz / 2
in
    arrow_up_m(r, x, y, sz, col, n, n)
end

fn draw_check(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val h2 = sz / 2
    val h3 = sz / 3
    val () = rect_at(r, x, y, 1, h2, 2, h3, col)
    val () = rect_at(r, x, y, 3, h2 + 2, 2, h3, col)
    val () = rect_at(r, x, y, 5, h3, 2, h2, col)
    val () = rect_at(r, x, y, 7, sz / 5, 2, h2, col)
in
end

(* Both diagonals of the sz by sz square, sz strokes each. *)
fun close_icon_m{s:nat | s <= PX_MAX}{m:nat | m <= s} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    sz: int(s),
    col: uint,
    m: int(m)
):<1> void =
    if m > 0 then let
        val i = sz - m
        val () = rect_at(r, x, y, i, i, 1, 1, col)
        val () = rect_at(r, x, y, m - 1, i, 1, 1, col)
    in
        close_icon_m(r, x, y, sz, col, m - 1)
    end else
        ()

fn draw_close_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void =
    close_icon_m(r, x, y, sz, col, sz)

fn draw_folder_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val () = rend_rect(r, x, y, sz / 2, 2, col)
    val () = rect_at(r, x, y, 0, 2, sz, sz - 2, col)
    val () = rect_at(r, x, y, 2, 4, sz - 4, sz - 6, col_bg())
in
end

fn draw_file_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val () = rect_at(r, x, y, 1, 0, sz - 2, sz, col)
    val () = rect_at(r, x, y, 3, 3, sz - 6, 1, col_bg())
    val () = rect_at(r, x, y, 3, 6, sz - 6, 1, col_bg())
    val () = rect_at(r, x, y, 3, 9, sz - 6, 1, col_bg())
in
end

(* A diagonal of n dots from (dx, dy): down to the right, or up to the right. *)
fun slant_down_m{n:nat | n <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    dx: PxSum,
    dy: PxSum,
    n: int(n),
    m: int(m),
    col: uint
):<1> void =
    if m > 0 then let
        val i = n - m
        val () = rect_at(r, x, y, dx + i, dy + i, 2, 2, col)
    in
        slant_down_m(r, x, y, dx, dy, n, m - 1, col)
    end else
        ()

fun slant_up_m{n:nat | n <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: UiIn,
    y: UiIn,
    dx: PxSum,
    dy: PxSum,
    n: int(n),
    m: int(m),
    col: uint
):<1> void =
    if m > 0 then let
        val i = n - m
        val () = rect_at(r, x, y, dx + i, dy - i, 2, 2, col)
    in
        slant_up_m(r, x, y, dx, dy, n, m - 1, col)
    end else
        ()

fn draw_search_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val ring = max(6, sz - 3)
    val rad = ring / 2
    val tr = col_clear()
    val () = rend_rrect_ex(r, x, y, ring, ring, rad, rad, rad, rad, tr, tr, 1, col, 1)
in
    slant_down_m(r, x, y, ring - 2, ring - 2, 4, 4, col)
end

fn draw_settings_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val mid = sz / 2
    val () = rect_at(r, x, y, 0, 2, sz, 1, col)
    val () = rect_at(r, x, y, 3, 1, 2, 3, col)
    val () = rect_at(r, x, y, 0, mid, sz, 1, col)
    val () = rect_at(r, x, y, sz - 5, mid - 1, 2, 3, col)
    val () = rect_at(r, x, y, 0, sz - 3, sz, 1, col)
    val () = rect_at(r, x, y, 2, sz - 4, 2, 3, col)
in
end

fn draw_plus_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val mid = sz / 2
    val () = rect_at(r, x, y, mid, 0, 1, sz, col)
    val () = rect_at(r, x, y, 0, mid, sz, 1, col)
in
end

fn draw_split_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val tr = col_clear()
    val () = rend_rrect_ex(r, x, y, sz, sz, 2, 2, 2, 2, tr, tr, 1, col, 1)
    val () = rect_at(r, x, y, sz / 2, 1, 1, sz - 2, col)
in
end

fn draw_sidebar_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val tr = col_clear()
    val h = max(6, sz - 2)
    val divider = max(4, sz / 3)
    val line_w = divider - 3
    val () = rend_rrect_ex(r, x, y + 1, sz, h, 3, 3, 3, 3, tr, tr, 1, col, 1)
    val () = rect_at(r, x, y, divider, 2, 1, h - 2, col)
    val () = rect_at(r, x, y, 2, 5, line_w, 1, col)
in
    rect_at(r, x, y, 2, 8, line_w, 1, col)
end

fn draw_edit_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val tr = col_clear()
    (* the pencil's strokes *)
    val steps = max(4, sz - 5)
    val () = rend_rrect_ex(r, x, y, sz, sz, 3, 3, 3, 3, tr, tr, 1, col, 1)
    val () = slant_up_m(r, x, y, 3, sz - 5, steps, steps, col)
in
    rect_at(r, x, y, 2, sz - 3, 2, 1, col)
end

fn draw_eye_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val tr = col_clear()
    val eh = max(6, sz / 2)
    val rad = eh / 2
    val () =
        rend_rrect_ex(r, x, y + px_half(sz - eh), sz, eh, rad, rad, rad, rad, tr, tr, 1, col, 1)
    val pr = max(2, eh / 4)
    val psz = pr * 2
in
    rend_rrect(r, x + px_half(sz - psz), y + px_half(sz - psz), psz, psz, pr, col)
end

(* An outlined folder with a plus inside: it sits on any background. *)
fn draw_new_folder_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val tr = col_clear()
    val body_h = max(6, sz - 3)
    val mid_x = sz / 2
    val mid_y = 2 + body_h / 2
    val () = rect_at(r, x, y, 1, 0, sz / 3, 2, col)
    val () = rend_rrect_ex(r, x, y + 2, sz, body_h, 2, 2, 2, 2, tr, tr, 1, col, 1)
    val () = rect_at(r, x, y, mid_x - 3, mid_y, 7, 1, col)
in
    rect_at(r, x, y, mid_x, mid_y - 3, 1, 7, col)
end

(* An upward arrow beside three lines of growing length. *)
fn draw_sort_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val room = max(4, sz - 8)
    val () = rect_at(r, x, y, 3, 1, 1, sz - 2, col)
    val () = rect_at(r, x, y, 2, 2, 3, 1, col)
    val () = rect_at(r, x, y, 1, 3, 5, 1, col)
    val () = rect_at(r, x, y, 8, 2, room / 3, 1, col)
    val () = rect_at(r, x, y, 8, sz / 2, room * 2 / 3, 1, col)
in
    rect_at(r, x, y, 8, sz - 3, room, 1, col)
end

(* A thin tick, two strokes: down to the right, then up to the right (the menu mark). *)
fn draw_tick_icon(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    (* the short stroke: a third of the size, at least 3 *)
    val short = max(3, sz / 3)
    val foot_y = sz - 3
    val () = slant_down_m(r, x, y, 0, foot_y - short, short, short, col)
in
    if sz >= short then
        slant_up_m(r, x, y, short, foot_y, sz - short, sz - short, col)
    else
        ()
end

fn draw_chevron_thin_r(r: !Rend, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void = let
    val n = sz / 2
in
    chevron_right_m(r, x, y, sz, col, n, n)
end

implement ui_draw_icon(f, r, icon, x, y, sz, col) =
    case+ icon of
    | UI_ICON_NONE() => ()
    | UI_ICON_RIGHT_ARROW() => draw_arrow_right(r, x, y, sz, col)
    | UI_ICON_DOWN_ARROW() => draw_arrow_down(r, x, y, sz, col)
    | UI_ICON_LEFT_ARROW() => draw_arrow_left(r, x, y, sz, col)
    | UI_ICON_UP_ARROW() => draw_arrow_up(r, x, y, sz, col)
    | UI_ICON_CHECK() => draw_check(r, x, y, sz, col)
    | UI_ICON_CHECK_EMPTY() => ui_draw_border(r, x, y, sz, sz, 1, col)
    | UI_ICON_CLOSE() => draw_close_icon(r, x, y, sz, col)
    | UI_ICON_FOLDER() => draw_folder_icon(r, x, y, sz, col)
    | UI_ICON_FILE() => draw_file_icon(r, x, y, sz, col)
    | UI_ICON_SEARCH() => draw_search_icon(r, x, y, sz, col)
    | UI_ICON_SETTINGS() => draw_settings_icon(r, x, y, sz, col)
    | UI_ICON_PLUS() => draw_plus_icon(r, x, y, sz, col)
    | UI_ICON_SPLIT() => draw_split_icon(r, x, y, sz, col)
    | UI_ICON_SIDEBAR() => draw_sidebar_icon(r, x, y, sz, col)
    | UI_ICON_EDIT() => draw_edit_icon(r, x, y, sz, col)
    | UI_ICON_EYE() => draw_eye_icon(r, x, y, sz, col)
    | UI_ICON_CHEVRON_RIGHT() => draw_chevron_thin_r(r, x, y, sz, col)
    | UI_ICON_NEW_FOLDER() => draw_new_folder_icon(r, x, y, sz, col)
    | UI_ICON_SORT() => draw_sort_icon(r, x, y, sz, col)
    | UI_ICON_TICK() => draw_tick_icon(r, x, y, sz, col)

fn icon_is_shown(icon: UiIcon):<> bool =
    case+ icon of
    | UI_ICON_NONE() => false
    | UI_ICON_RIGHT_ARROW() => true
    | UI_ICON_DOWN_ARROW() => true
    | UI_ICON_LEFT_ARROW() => true
    | UI_ICON_UP_ARROW() => true
    | UI_ICON_CHECK() => true
    | UI_ICON_CHECK_EMPTY() => true
    | UI_ICON_CLOSE() => true
    | UI_ICON_FOLDER() => true
    | UI_ICON_FILE() => true
    | UI_ICON_SEARCH() => true
    | UI_ICON_SETTINGS() => true
    | UI_ICON_PLUS() => true
    | UI_ICON_SPLIT() => true
    | UI_ICON_SIDEBAR() => true
    | UI_ICON_EDIT() => true
    | UI_ICON_EYE() => true
    | UI_ICON_CHEVRON_RIGHT() => true
    | UI_ICON_NEW_FOLDER() => true
    | UI_ICON_SORT() => true
    | UI_ICON_TICK() => true

implement ui_divider(r, x, y, len, is_vert) =
    if is_vertical(is_vert) then
        rend_rect(r, x, y, 1, len, col_line())
    else
        rend_rect(r, x, y, len, 1, col_line())

fn badge_sized(
    f: !Font,
    r: !Rend,
    x: UiX,
    y: UiY,
    s: string,
    n: Sz,
    bg_col: uint,
    text_col: uint
):<1> void = let
    val tw = font_width(f, r, c_str_ptr(s), n)
    val bw = arith_add(tw, 14)
    val bh = font_line_h(f) + 2
    val rad = arith_ndiv(bh, 2)
    val () = rend_rrect_ex(r, x, y, bw, bh, rad, rad, rad, rad, bg_col, bg_col, 1, col_line(), 1)
    (* s is already measured (n): drawn with that length, the drawn width unused. *)
    val () = seen_int(font_draw(f, r, arith_add(x, 7), y + 1, c_str_ptr(s), n, text_col))
in
end

(* A badge text too long to be a size (os/cstr.sats) draws no badge. *)
implement ui_badge(f, r, x, y, s, bg_col, text_col) =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => badge_sized(f, r, x, y, s, n, bg_col, text_col)
    | ~StrlenTooLong() => ()
