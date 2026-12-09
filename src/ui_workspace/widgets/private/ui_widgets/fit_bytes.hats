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
    last_fit: [l:nat] int(l)
): [k:nat] int(k) =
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
fun fit_in_copy{n:nat}(
    f: !Font,
    r: !Rend,
    p: ptr,
    copy: &Buf >> _,
    n: int(n),
    max_w: int
): [k:nat] int(k) = let
    val () = buf_index_var(copy)
    val () = bufn_reserve(copy, n)
    val fit = fit_bytes_m(f, r, p, copy, n, max_w, 0, 0)
    val () = buf_unindex_var(copy)
in
    fit
end

(* The number of leading bytes of p[0, n) that fit max_w pixels. A negative n is rejected visibly
   (0 bytes); no width or no bytes fit nothing. *)
fun fit_str_bytes(f: !Font, r: !Rend, p: ptr, n: int, max_w: int): [k:nat] int(k) = let
    val m = airlock_int(n)
in
    if m < 0 then let
        val () = println!("event=fit_str_bytes status=rejected reason=negative_length length=", n)
    in
        0
    end else if ile(max_w, 0) then
        0
    else if m = 0 then
        0
    else if ile(font_width(f, r, p, m), max_w) then
        m
    else let
        (* the bytes are read from a checked copy, never through the raw pointer *)
        var copy = buf_make(m)
        val () = buf_append(copy, p, m)
        val fit = fit_in_copy(f, r, p, copy, m, max_w)
        val () = buf_free(copy)
    in
        fit
    end
end

implement ui_fit_str_bytes(f, r, p, n, max_w) = fit_str_bytes(f, r, p, n, max_w)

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

(* The face of callers outside this directory, which still hold a bool. *)
implement ui_align_in_span(cw, tw, centered) = ui_align_in_span_of(cw, tw, toggle_of(centered))

fun ui_draw_fitted_in{bwn,pl,pr:nat}(
    f: !Font,
    r: !Rend,
    bx: int,
    by: int,
    bw: int(bwn),
    bh: int,
    pad_l: int(pl),
    pad_r: int(pr),
    centered: Toggle,
    p: ptr,
    n: int,
    col: uint
): void = let
    val (pf_span | off, cw) = ui_inner_span(bw, pad_l, pad_r)
    prval SpanFits() = pf_span
in
    if ile(cw, 0) orelse ile(n, 0) orelse ile(bh, 0) then
        ()
    else let
        val cx = iadd(bx, off)
        val ty = iadd(by, idiv(isub(bh, font_line_h(f)), 2))
        val () = rend_clip_push(r, cx, by, cw, bh)
        val tw_n = font_width(f, r, p, n)
        val () =
            if tw_n <= cw then let
                val dx = ui_align_in_span_of(cw, tw_n, centered)
            in
                (* The drawn width carries no meaning here: the text is placed from the box. *)
                seen_int(font_draw(f, r, iadd(cx, dx), ty, p, n, col))
            end else let
                val ell_w = font_width(f, r, c_str_ptr("…"), 3)
            in
                if cw > ell_w then let
                    val fit_n = fit_str_bytes(f, r, p, n, cw - ell_w)
                    val adv =
                        if igt(fit_n, 0) then
                            font_draw(f, r, cx, ty, p, fit_n, col)
                        else
                            0
                in
                    draw_s(f, r, iadd(cx, adv), ty, "…", col)
                end else let
                    val fit_n = fit_str_bytes(f, r, p, n, cw)
                in
                    (* The drawn width carries no meaning here: nothing follows the cut text. *)
                    if igt(fit_n, 0) then seen_int(font_draw(f, r, cx, ty, p, fit_n, col)) else ()
                end
            end
    in
        rend_clip_pop(r)
    end
end

(* A box of no width draws nothing; a negative padding is rejected visibly, never clamped to 0. *)
fun ui_draw_fitted_raw(
    f: !Font,
    r: !Rend,
    bx: int,
    by: int,
    bw: int,
    bh: int,
    pad_l: int,
    pad_r: int,
    centered: Toggle,
    p: ptr,
    n: int,
    col: uint
): void = let
    val w = airlock_int(bw)
    val pl = airlock_int(pad_l)
    val pr = airlock_int(pad_r)
in
    if w <= 0 then
        ()
    else if pl < 0 then
        println!("event=ui_draw_fitted status=rejected reason=negative_pad_left value=", pad_l)
    else if pr < 0 then
        println!("event=ui_draw_fitted status=rejected reason=negative_pad_right value=", pad_r)
    else
        ui_draw_fitted_in(f, r, bx, by, w, bh, pl, pr, centered, p, n, col)
end

implement ui_draw_fitted_text(f, r, bx, by, bw, bh, pad_l, pad_r, centered, text, col) =
    ui_draw_fitted_raw(
        f,
        r,
        bx,
        by,
        bw,
        bh,
        pad_l,
        pad_r,
        centered,
        c_str_ptr(text),
        c_strlen(text),
        col
    )

implement ui_draw_fitted_buf(f, r, bx, by, bw, bh, pad_l, pad_r, centered, b, col) =
    ui_draw_fitted_raw(f, r, bx, by, bw, bh, pad_l, pad_r, centered, buf_ptr(b), buf_len(b), col)

fun ui_cell_bg(
    r: !Rend,
    x: int,
    y: int,
    w: int,
    h: int,
    is_selected: Toggle,
    is_hover: Toggle
): void = let
    val pad_y = iadd(y, 2)
    val pad_h = imax(1, isub(h, 4))
in
    if is_on(is_selected) then
        rend_rrect(r, x, pad_y, w, pad_h, 6, col_accent_soft())
    else if is_on(is_hover) then
        rend_rrect(r, x, pad_y, w, pad_h, 6, col_surface())
    else
        ()
end

fun ui_cell_expander(
    f: !Font,
    r: !Rend,
    x_cur: &int >> _,
    y: int,
    h: int,
    is_expandable: Toggle,
    is_expanded: Toggle,
    is_hover: Toggle
): void =
    if is_on(is_expandable) then let
        val () = ui_expander(f, r, x_cur, iadd(y, idiv(isub(h, 8), 2)), is_expanded, is_hover)
        val () = x_cur := iadd(x_cur, 16)
    in
    end else let
        val () = x_cur := iadd(x_cur, 16)
    in
    end

fun ui_cell_icon(
    f: !Font,
    r: !Rend,
    x_cur: &int >> _,
    y: int,
    h: int,
    icon: int,
    is_selected: Toggle
): void =
    if igt(icon, 0) then let
        val icol =
            if is_on(is_selected) then
                col_accent()
            else
                col_muted()
        val () = ui_draw_icon(f, r, icon, x_cur, iadd(y, idiv(isub(h, 12), 2)), 12, icol)
        val () = x_cur := iadd(x_cur, 18)
    in
    end else
        ()

(* Room kept at a cell's right edge: its value and a gap, or the plain margin. *)
macdef CELL_PLAIN_MARGIN = 6

fun ui_cell_value_reserve(value_w: int): int = iadd(value_w, 14)

implement ui_cell_label_room(w, depth, value_w) = let
    val lead = iadd(iadd(8, imul(depth, UI_TREE_INDENT_PIXELS)), 16)
    val reserve =
        if igt(value_w, 0) then
            ui_cell_value_reserve(value_w)
        else
            CELL_PLAIN_MARGIN
    val room = airlock_int(isub(w, iadd(lead, reserve)))
in
    (* a cell narrower than its indent and value leaves no label room *)
    if room >= 0 then room else 0
end

fun ui_cell_label(
    f: !Font,
    r: !Rend,
    x: int,
    w: int,
    y: int,
    h: int,
    x_cur: int,
    lcol: uint,
    label: string,
    vlen: int,
    vw: int
): void = let
    val res_r =
        if igt(vlen, 0) then
            ui_cell_value_reserve(vw)
        else
            CELL_PLAIN_MARGIN
    (* clamp: a cell narrower than its indent, icon and value leaves no label room; the box is empty *)
    val box_w = imax(0, isub(iadd(x, w), iadd(x_cur, res_r)))
in
    ui_draw_fitted_text(f, r, x_cur, y, box_w, h, 0, 0, Off, label, lcol)
end

fun ui_cell_value(
    f: !Font,
    r: !Rend,
    x: int,
    w: int,
    y: int,
    h: int,
    x_cur: int,
    value_text: string,
    vlen: int,
    vw: int
): void =
    if igt(vlen, 0) then let
        val right_x = iadd(x, w)
        val vx = imax(x_cur, isub(right_x, iadd(vw, 12)))
        (* clamp: a cell narrower than its indent leaves no value room; the box is empty *)
        val bw = imax(0, isub(right_x, vx))
    in
        ui_draw_fitted_text(f, r, vx, y, bw, h, 2, 10, Off, value_text, col_muted())
    end else
        ()

(* One guide line per depth level; m counts the levels left. *)
fun draw_cell_guides_m{e:nat}{m:nat | m <= e} .<m>. (
    r: !Rend,
    x: int,
    y: int,
    h: int,
    depth: int(e),
    m: int(m)
): void =
    if m > 0 then let
        val d = depth - m
        val gx = iadd(x, iadd(12, imul(d, UI_TREE_INDENT_PIXELS)))
        val () = rend_rect(r, gx, y, 1, h, col_tree_guide())
    in
        draw_cell_guides_m(r, x, y, h, depth, m - 1)
    end else
        ()

fun draw_cell_guides(r: !Rend, x: int, y: int, h: int, depth: int): void = let
    val e = airlock_int(depth)
in
    if e > 0 then
        draw_cell_guides_m(r, x, y, h, e, e)
    else
        ()
end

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
    val () = draw_cell_guides(r, x, y, h, depth)
    val x_indent = iadd(iadd(x, 8), imul(depth, UI_TREE_INDENT_PIXELS))
    var x_cur: int = x_indent
    val () = ui_cell_expander(f, r, x_cur, y, h, is_expandable, is_expanded, is_hover)
    val () = ui_cell_icon(f, r, x_cur, y, h, icon, is_selected)
    val lcol =
        if is_on(is_selected) then
            col_white()
        else
            col_text()
    val vlen = c_strlen(value_text)
    val vw =
        if igt(vlen, 0) then
            font_width(f, r, c_str_ptr(value_text), vlen)
        else
            0
    val () = ui_cell_label(f, r, x, w, y, h, x_cur, lcol, label, vlen, vw)
    val () = ui_cell_value(f, r, x, w, y, h, x_cur, value_text, vlen, vw)
in
end

fun ui_loading_track(r: !Rend, mx: int, my: int, progress_pct: int): void = let
    val track_x = iadd(mx, LOADING_MARGIN)
    val track_y = iadd(my, LOADING_TRACK_Y_OFFSET)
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
    val clamped = imin(100, progress_pct)
    val fill_w = idiv(imul(track_w, clamped), 100)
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
    val mx = idiv(isub(w, mw), 2)
    val my = idiv(isub(h, mh), 2)
    val () = ui_pane_begin(r, mx, my, mw, mh, col_side())
    val () = draw_s(f, r, iadd(mx, LOADING_MARGIN), iadd(my, LOADING_MARGIN), title, col_heading())
    val () = ui_loading_track(r, mx, my, progress_pct)
    val () = draw_s(
        f,
        r,
        iadd(mx, LOADING_MARGIN),
        iadd(my, LOADING_STATUS_Y_OFFSET),
        status_msg,
        col_muted()
    )
in
end

macdef CODE_GUTTER_WIDTH = 44
macdef CODE_BP_DOT_SIZE = 8

fun format_line_num(n: int, b: &Buf >> Buf): void = let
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

fun code_breakpoint_dot(r: !Rend, x: int, y: int, h: int, has_bp: Toggle): void =
    if is_on(has_bp) then let
        val dot_sz = CODE_BP_DOT_SIZE
        val dot_y = iadd(y, idiv(isub(h, dot_sz), 2))
        val () = rend_rect(r, iadd(x, 6), dot_y, dot_sz, dot_sz, col_danger())
    in
    end else
        ()

fun code_draw_line_num(f: !Font, r: !Rend, x: int, y: int, h: int, line_num: int): void = let
    var num_b = buf_make(CODE_DRAW_LINE_NUM_NUM_B_INITIAL_BYTES)
    val () = format_line_num(line_num, num_b)
    val num_len = buf_len(num_b)
    val num_w = font_width_buf(f, r, num_b, num_len)
    val ty = iadd(y, idiv(isub(h, font_line_h(f)), 2))
    val num_x = isub(iadd(x, CODE_GUTTER_WIDTH - 6), num_w)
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
    val () = rend_rect(r, iadd(x, gutter_w), y, 1, h, col_line())
    val () = code_breakpoint_dot(r, x, y, h, has_bp)
    val () = code_draw_line_num(f, r, x, y, h, line_num)
    val ty = iadd(y, idiv(isub(h, font_line_h(f)), 2))
    val tcol =
        if is_on(is_active) then
            col_white()
        else
            col_text()
    val () = draw_s(f, r, iadd(x, gutter_w + 8), ty, code_text, tcol)
in
end

implement ui_error_label(f, r, x, y, text) = draw_s(f, r, x, y, text, col_danger())

implement ui_help_label(f, r, x, y, text) = draw_s(f, r, x, y, text, col_muted())
