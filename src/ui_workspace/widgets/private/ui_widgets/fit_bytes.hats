staload "data_font/text/font_text_draw.sats"

(* i < j <= n: a UTF-8 step is at least one byte and is clamped at n. The result is the byte count
   that fits: last_fit, or n when the whole tail fits. *)
fun fit_bytes_m{c:nat | c <= SZ_MAX}{i,n:int | 0 <= i; i <= n; n <= c} .<n-i>. (
    f: !Font,
    r: !Rend,
    p: ptr,
    src: !BufN(c),
    n: int(n),
    max_w: UiLen,
    i: int(i),
    last_fit: [l:nat | l <= n] int(l)
):<1> [k:nat | k <= n] int(k) =
    if i < n then let
        val e = i + fit_step(src, i)
    in
        if e >= n then let
            val w = font_width(f, r, p, n)
        in
            if w <= max_w then n else last_fit
        end else let
            val w = font_width(f, r, p, e)
        in
            if w <= max_w then
                fit_bytes_m(f, r, p, src, n, max_w, e, e)
            else
                last_fit
        end
    end else
        last_fit

(* The start of the character byte i lies in. *)
fun fit_start{c:nat}{i:nat | i < c} .<i>. (
    src: !BufN(c),
    i: int(i)
):<> [k:nat | k <= i] int(k) = let
    val b = bufn_get(src, i)
in
    if i = 0 then
        0
    else if b < 128 then
        i
    else if b >= 192 then
        i
    else
        fit_start(src, i - 1)
end

(* From byte i, a start, on when p[0, i) fits, else from the character before it. *)
fun fit_about{c:nat | c <= SZ_MAX}{i,n:nat | i < n; n <= c} .<i>. (
    f: !Font,
    r: !Rend,
    p: ptr,
    src: !BufN(c),
    n: int(n),
    max_w: UiLen,
    i: int(i)
):<1> [k:nat | k <= n] int(k) =
    if i = 0 then
        fit_bytes_m(f, r, p, src, n, max_w, 0, 0)
    else if font_width(f, r, p, i) <= max_w then
        fit_bytes_m(f, r, p, src, n, max_w, i, i)
    else let
        val before = fit_start(src, i - 1)
    in
        fit_about(f, r, p, src, n, max_w, before)
    end

(* The byte a text of n bytes and w pixels is cut at for max_w of them, were its characters all as wide. *)
fn fit_guess{n:pos | n <= SZ_MAX}(n: int(n), w: PxNat, max_w: UiLen):<> natLt(n) = let
    (* in 64ths of a pixel *)
    val one = max(1, arith_ndiv(64 * w, n))
    (* clamp: a text that is cut is wider than this *)
    val room = max(0, min(PX_MAX_VALUE, max_w))
in
    (* clamp: a guess only *)
    max(0, min(n - 1, arith_ndiv(64 * room, one)))
end

(* The copy was made for n bytes; bufn_reserve states n <= capacity as a static index. The text is w wide as a whole.
   Each width asked for is a text to shape, so the search begins where the cut is likely, not at the first character. *)
fn fit_in_copy{n:pos | n <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    p: ptr,
    copy: &Buf >> _,
    n: int(n),
    w: PxNat,
    max_w: UiLen
):<1> [k:nat | k <= n] int(k) = let
    val () = buf_index_var(copy)
    val () = bufn_reserve(copy, n)
    val near = fit_start(copy, fit_guess(n, w, max_w))
    val fit = fit_about(f, r, p, copy, n, max_w, near)
    val () = buf_unindex_var(copy)
in
    fit
end

implement ui_fit_str_bytes(f, r, p, n, max_w) =
    if n <= 0 then
        0
    else if max_w <= 0 then
        0
    else let
        val w = font_width(f, r, p, n)
    in
        if w <= max_w then
            n
        else if n > SZ_MAX_VALUE then
            0
        else let
            (* the bytes are read from a checked copy, never through the raw pointer *)
            var copy = buf_make(n)
            val () = buf_append(copy, p, n)
            val fit = fit_in_copy(f, r, p, copy, n, w, max_w)
            val () = buf_free(copy)
        in
            fit
        end
    end

(* pl + pr <= bw is tested as pr <= bw - pl, so no sum of two paddings is formed. *)
implement ui_inner_span(bw, pl, pr) =
    if pl <= bw then (
        if pr <= bw - pl then
            (SpanFits() | pl, bw - pl - pr)
        else
            (SpanFits() | pl, 0)
    ) else
        (SpanFits() | 0, 0)

implement ui_align_in_span_of(cw, tw, centered) =
    case+ centered of
    | On() => (cw - tw) / 2
    | Off() => 0

(* The n bytes at p drawn in a cw wide span from cx: whole when they fit, else cut with an ellipsis,
   or only cut when even the ellipsis has no room. *)
fn ui_draw_in_span{x:int}{cw:nat | UI_BOX(x,cw)}(
    f: !Font,
    r: !Rend,
    cx: int(x),
    ty: UiIn,
    cw: int(cw),
    centered: Toggle,
    p: ptr,
    n: Nat,
    col: uint
):<1> void = let
    val tw_n = font_width(f, r, p, n)
in
    if tw_n <= cw then let
        val dx = ui_align_in_span_of(cw, tw_n, centered)
    in
        (* The drawn width carries no meaning here: the text is placed from the box. *)
        seen_int(font_draw(f, r, cx + dx, ty, p, n, col))
    end else let
        val ell_w = font_width(f, r, c_str_ptr("…"), 3)
    in
        if cw > ell_w then let
            val fit_n = ui_fit_str_bytes(f, r, p, n, cw - ell_w)
            val adv = (
                if fit_n > 0 then
                    font_draw(f, r, cx, ty, p, fit_n, col)
                else
                    0
            ): PxNat
        in
            draw_s(f, r, cx + adv, ty, "…", col)
        end else let
            val fit_n = ui_fit_str_bytes(f, r, p, n, cw)
        in
            (* The drawn width carries no meaning here: nothing follows the cut text. *)
            if fit_n > 0 then seen_int(font_draw(f, r, cx, ty, p, fit_n, col)) else ()
        end
    end
end

(* A box of no width or height, or no text, draws nothing. *)
fn ui_draw_fitted_raw{x,w:int | UI_BOX(x,w)}(
    f: !Font,
    r: !Rend,
    bx: int(x),
    by: UiY,
    bw: int(w),
    bh: UiLen,
    pad_l: UiPad,
    pad_r: UiPad,
    centered: Toggle,
    p: ptr,
    n: Nat,
    col: uint
):<1> void =
    if bw > 0 then let
        val (pf_span | off, cw) = ui_inner_span(bw, pad_l, pad_r)
        prval SpanFits() = pf_span
    in
        if cw <= 0 orelse n <= 0 orelse bh <= 0 then
            ()
        else let
            val cx = bx + off
            val (pf_clip | outer) = rend_clip_push(r, cx, by, cw, bh)
            val ty = centered_at(by, bh, font_line_h(f))
            val () = ui_draw_in_span(f, r, cx, ty, cw, centered, p, n, col)
        in
            rend_clip_pop(pf_clip | r, outer)
        end
    end else
        ()

(* A text too long to be a size (os/cstr.sats) draws nothing. *)
implement ui_draw_fitted_text(f, r, bx, by, bw, bh, pad_l, pad_r, centered, text, col) =
    case+ strlen_of(text) of
    | ~StrlenFits(n) =>
        ui_draw_fitted_raw(f, r, bx, by, bw, bh, pad_l, pad_r, centered, c_str_ptr(text), n, col)
    | ~StrlenTooLong() => ()

implement ui_draw_fitted_buf(f, r, bx, by, bw, bh, pad_l, pad_r, centered, b, col) =
    ui_draw_fitted_raw(f, r, bx, by, bw, bh, pad_l, pad_r, centered, buf_ptr(b), buf_len(b), col)

fn ui_cell_bg(
    r: !Rend,
    x: UiX,
    y: UiY,
    w: UiLen,
    h: UiLen,
    is_selected: Toggle,
    is_hover: Toggle
):<1> void = let
    val pad_h = max(1, h - 4)
in
    if is_on(is_selected) then
        rend_rrect(r, x, y + 2, w, pad_h, 6, col_accent_soft())
    else if is_on(is_hover) then
        rend_rrect(r, x, y + 2, w, pad_h, 6, col_surface())
    else
        ()
end

(* A cell's parts from its left edge: the margin and the indent, the expander, then an icon if it has
   one, then the label. *)
stadef CELL_LEAD_MAX = 8 + 22 * TREE_DEPTH_MAX + 34
typedef CellLead = [v:nat | v <= CELL_LEAD_MAX] int(v)

macdef CELL_EXPANDER_WIDTH = 16
macdef CELL_ICON_WIDTH = 18

fn cell_indent{d:nat | d <= TREE_DEPTH_MAX}(depth: int(d)):<> int(8 + 22 * d) =
    8 + UI_TREE_INDENT_PIXELS * depth

(* Room kept at a cell's right edge: its value and a gap, or the plain margin without a value. *)
fn cell_reserve(value_w: PxNat):<> PxSumNat = if value_w > 0 then value_w + 14 else 6

(* The room between the parts on the left and what is kept on the right. *)
fn cell_room{w,l:int | ~UI_PX_MAX <= w; w <= UI_PX_MAX; 0 <= l; l <= CELL_LEAD_MAX}(
    w: int(w),
    lead: int(l),
    value_w: PxNat
):<> [v:nat | v == 0 || l + v <= w] int(v) =
    (* clamp: a cell narrower than its indent, icon and value leaves no label room *)
    max(0, w - lead - cell_reserve(value_w))

implement ui_cell_label_room(w, depth, value_w) =
    cell_room(w, cell_indent(depth) + CELL_EXPANDER_WIDTH, value_w)

fn ui_cell_value(
    f: !Font,
    r: !Rend,
    x: UiX,
    y: UiY,
    w: UiLen,
    h: UiLen,
    lead: CellLead,
    value_text: string,
    value_w: PxNat
):<1> void = let
    val left = max(lead, w - (value_w + 12))
    (* clamp: a cell narrower than its indent leaves no value room; the box is empty *)
    val bw = max(0, w - left)
in
    ui_draw_fitted_text(f, r, x + left, y, bw, h, 2, 10, Off, value_text, col_muted())
end

(* One guide line per depth level; m counts the levels left. *)
fun draw_cell_guides_m{e:nat | e <= TREE_DEPTH_MAX}{m:nat | m <= e} .<m>. (
    r: !Rend,
    x: UiX,
    y: UiY,
    h: UiLen,
    depth: int(e),
    m: int(m)
):<1> void =
    if m > 0 then let
        val () =
            rect_at(r, x, y, 12 + UI_TREE_INDENT_PIXELS * (depth - m), 0, 1, h, col_tree_guide())
    in
        draw_cell_guides_m(r, x, y, h, depth, m - 1)
    end else
        ()

implement ui_cell(
    f,
    r,
    x,
    y,
    w,
    h,
    depth,
    is_expandable,
    is_expanded,
    icon,
    label,
    value_text,
    is_selected,
    is_hover
) = let
    val () = ui_cell_bg(r, x, y, w, h, is_selected, is_hover)
    val () = draw_cell_guides_m(r, x, y, h, depth, depth)
    val indent = cell_indent(depth)
    val () =
        if is_on(is_expandable) then
            ui_expander(f, r, x + indent, centered_at(y, h, 8), is_expanded, is_hover)
        else
            ()
    val icon_at = indent + CELL_EXPANDER_WIDTH
    val has_icon = icon_is_shown(icon)
    val () =
        if has_icon then
            ui_draw_icon(
                f,
                r,
                icon,
                x + icon_at,
                centered_at(y, h, 12),
                12,
                if is_on(is_selected) then
                    col_accent()
                else
                    col_muted()
            )
        else
            ()
    val lead = (
        if has_icon then
            icon_at + CELL_ICON_WIDTH
        else
            icon_at
    ): CellLead
    val lcol =
        if is_on(is_selected) then
            col_white()
        else
            col_text()
    (* a value too long to be a size (os/cstr.sats) takes no width *)
    val has_value = not(cstr_is_empty(value_text))
    val vw = (
        case+ strlen_of(value_text) of
        | ~StrlenFits(vlen) =>
            if vlen > 0 then
                font_width(f, r, c_str_ptr(value_text), vlen)
            else
                0
        | ~StrlenTooLong() => 0
    ): PxNat
    val () =
        ui_draw_fitted_text(f, r, x + lead, y, cell_room(w, lead, vw), h, 0, 0, Off, label, lcol)
in
    if has_value then
        ui_cell_value(f, r, x, y, w, h, lead, value_text, vw)
    else
        ()
end

fn ui_loading_track(r: !Rend, mx: UiIn, my: UiIn, progress_pct: natLte(100)):<1> void = let
    val track_x = arith_add(mx, LOADING_MARGIN)
    val track_y = arith_add(my, LOADING_TRACK_Y_OFFSET)
    val track_w = LOADING_MODAL_WIDTH - LOADING_MARGIN * 2
    val rad = LOADING_TRACK_HEIGHT / 2
    val () = rend_rrect_ex(
        r,
        track_x,
        track_y,
        track_w,
        LOADING_TRACK_HEIGHT,
        rad,
        rad,
        rad,
        rad,
        col_bar(),
        col_bar(),
        1,
        col_line(),
        1
    )
    val fill_w = quotient(track_w * progress_pct, 100)
    val () =
        if fill_w > 0 then
            rend_rrect(r, track_x, track_y, fill_w, LOADING_TRACK_HEIGHT, rad, col_accent())
        else
            ()
in
end

implement ui_loading_overlay(f, r, w, h, progress_pct, title, status_msg) = let
    val () = rend_rect(r, 0, 0, w, h, col_overlay())
    val mw = LOADING_MODAL_WIDTH
    val mh = LOADING_MODAL_HEIGHT
    val mx = centered_at(0, w, mw)
    val my = centered_at(0, h, mh)
    val () = ui_pane_begin(r, mx, my, mw, mh, col_side())
    val () = draw_s(
        f,
        r,
        arith_add(mx, LOADING_MARGIN),
        arith_add(my, LOADING_MARGIN),
        title,
        col_heading()
    )
    val () = ui_loading_track(r, mx, my, progress_pct)
    val () = draw_s(
        f,
        r,
        arith_add(mx, LOADING_MARGIN),
        arith_add(my, LOADING_STATUS_Y_OFFSET),
        status_msg,
        col_muted()
    )
in
end

implement ui_error_label(f, r, x, y, text) = draw_s(f, r, x, y, text, col_danger())

implement ui_help_label(f, r, x, y, text) = draw_s(f, r, x, y, text, col_muted())
