staload "data_font/text/font_text_draw.sats"

(* i < j <= n: a UTF-8 step is at least one byte and is clamped at n. The result is the byte count
   that fits: last_fit, or n when the whole tail fits. *)
fun fit_bytes_m{c:nat | c <= SZ_MAX}{i,n:int | 0 <= i; i <= n; n <= c} .<n-i>. (
    f: !Font,
    r: !Rend,
    p: ptr,
    src: !BufN(c),
    n: int(n),
    max_w: int,
    i: int(i),
    last_fit: [l:nat | l <= n] int(l)
):<1> [k:nat | k <= n] int(k) =
    if i < n then let
        val e = i + fit_step(src, i)
    in
        if e >= n then let
            val w = font_width(f, r, p, n)
        in
            if ile(w, max_w) then n else last_fit
        end else let
            val w = font_width(f, r, p, e)
        in
            if ile(w, max_w) then
                fit_bytes_m(f, r, p, src, n, max_w, e, e)
            else
                last_fit
        end
    end else
        last_fit

(* The copy was made for n bytes; bufn_reserve states n <= capacity as a static index. *)
fn fit_in_copy{n:nat}(
    f: !Font,
    r: !Rend,
    p: ptr,
    copy: &Buf >> _,
    n: int(n),
    max_w: int
):<1> [k:nat | k <= n] int(k) = let
    val () = buf_index_var(copy)
    val () = bufn_reserve(copy, n)
    val fit = fit_bytes_m(f, r, p, copy, n, max_w, 0, 0)
    val () = buf_unindex_var(copy)
in
    fit
end

implement ui_fit_str_bytes(f, r, p, n, max_w) =
    if n <= 0 then
        0
    else if ile(max_w, 0) then
        0
    else if ile(font_width(f, r, p, n), max_w) then
        n
    else let
        (* the bytes are read from a checked copy, never through the raw pointer *)
        var copy = buf_make(n)
        val () = buf_append(copy, p, n)
        val fit = fit_in_copy(f, r, p, copy, n, max_w)
        val () = buf_free(copy)
    in
        fit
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
    ty: int,
    cw: int(cw),
    centered: Toggle,
    p: ptr,
    n: Int,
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
                if igt(fit_n, 0) then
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
            if igt(fit_n, 0) then seen_int(font_draw(f, r, cx, ty, p, fit_n, col)) else ()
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
    n: Int,
    col: uint
):<1> void =
    if bw > 0 then let
        val (pf_span | off, cw) = ui_inner_span(bw, pad_l, pad_r)
        prval SpanFits() = pf_span
    in
        if ile(cw, 0) orelse ile(n, 0) orelse ile(bh, 0) then
            ()
        else let
            val cx = bx + off
            val () = rend_clip_push(r, cx, by, cw, bh)
            val ty = centered_at(by, bh, font_line_h(f))
            val () = ui_draw_in_span(f, r, cx, ty, cw, centered, p, n, col)
        in
            rend_clip_pop(r)
        end
    end else
        ()

(* A text too long to be a size (os/cstr.sats) draws nothing. *)
implement ui_draw_fitted_text(f, r, bx, by, bw, bh, pad_l, pad_r, centered, text, col) = let
    val n = strlen_of(text)
in
    if strlen_fits(n) then
        ui_draw_fitted_raw(f, r, bx, by, bw, bh, pad_l, pad_r, centered, c_str_ptr(text), n, col)
    else
        ()
end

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
    val has_icon = igt(icon, 0)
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
    val vw =
        (let
            val vlen = strlen_of(value_text)
        in
            if strlen_fits(vlen) then
                if vlen > 0 then
                    font_width(f, r, c_str_ptr(value_text), vlen)
                else
                    0
            else
                0
        end): PxNat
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
        if igt(fill_w, 0) then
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

macdef CODE_GUTTER_WIDTH = 44
macdef CODE_BP_DOT_SIZE = 8

fn format_line_num(n: int, b: &Buf >> Buf):<1> void = let
    val () = buffer_clear(b)
    val s0 =
        if ilt(n, 10) then
            "   "
        else if ilt(n, 100) then
            "  "
        else if ilt(n, 1000) then
            " "
        else
            ""
    val () = buffer_append_string(b, s0)
    val () = buffer_append_integer(b, if igt(n, 0) then n else 0)
in
end

fn code_breakpoint_dot(r: !Rend, x: Px, y: Px, h: PxNat, has_bp: Toggle):<1> void =
    if is_on(has_bp) then let
        val dot_sz = CODE_BP_DOT_SIZE
        val dot_y = centered_at(y, h, dot_sz)
        val () = rend_rect(r, arith_add(x, 6), dot_y, dot_sz, dot_sz, col_danger())
    in
    end else
        ()

fn code_draw_line_num(f: !Font, r: !Rend, x: Px, y: Px, h: PxNat, line_num: int):<1> void = let
    var num_b = buf_make(CODE_DRAW_LINE_NUM_NUM_B_INITIAL_BYTES)
    val () = format_line_num(line_num, num_b)
    val num_len = buf_len(num_b)
    val num_w = font_width_buf(f, r, num_b, num_len)
    val ty = centered_at(y, h, font_line_h(f))
    val num_x = arith_sub(arith_add(x, CODE_GUTTER_WIDTH - 6), num_w)
    (* The drawn width carries no meaning here: the number is right-aligned by its measured width above. *)
    val () = seen_int(font_draw_buf(f, r, num_x, ty, num_b, num_len, col_muted()))
    val () = buf_free(num_b)
in
end

implement ui_code_slice(f, r, x, y, w, h, line_num, code_text, is_active, has_bp, is_hover) = let
    val () =
        if is_on(is_active) then
            rend_rect(r, x, y, w, h, col_side())
        else if is_on(is_hover) then
            rend_rect(r, x, y, w, h, col_bar())
        else
            ()
    val gutter_w = CODE_GUTTER_WIDTH
    val () = rend_rect(r, arith_add(x, gutter_w), y, 1, h, col_line())
    val () = code_breakpoint_dot(r, x, y, h, has_bp)
    val () = code_draw_line_num(f, r, x, y, h, line_num)
    val ty = centered_at(y, h, font_line_h(f))
    val tcol =
        if is_on(is_active) then
            col_white()
        else
            col_text()
    val () = draw_s(f, r, arith_add(x, gutter_w + 8), ty, code_text, tcol)
in
end

implement ui_error_label(f, r, x, y, text) = draw_s(f, r, x, y, text, col_danger())

implement ui_help_label(f, r, x, y, text) = draw_s(f, r, x, y, text, col_muted())
