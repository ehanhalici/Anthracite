staload "data_font/text/font_text_draw.sats"
staload "data_font/atlas/font_glyph.sats"

fun line_at_y{nD1,tD1:nat}(d: !DocOf(nD1, tD1), docy: int, i: int, best: int): [r:nat] int(r) = let
    val n = doc_nlines(d)
in
    line_y_bsearch_m(d, docy, 0, n - 1, 0)
end

fun line_at_y_fast{nD1,tD1:nat}(d: !DocOf(nD1, tD1), docy: int, lh: int): [r:nat] int(r) = let
    val n = doc_nlines(d)
    val () = (* unused parameter: rows carry their own heights *) seen_int(lh)
in
    if ile(n, 1) then 0 else line_at_y(d, docy, 0, 0)
end

fun plain_row_step{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    colx: int,
    yy: int,
    safe_lh: int,
    wc: int,
    row: int,
    rows: int,
    scratch: &Buf >> _
): void = let
    val rst = (
        if wc > 0 then
            doc_advance_cps(d, st, en, imul(row, wc))
        else
            st
    ): int
    val ren = (
        if wc > 0 then
            doc_advance_cps(d, rst, en, wc)
        else
            en
    ): int
    val base_x = row_base_pos(f, r, d, rst, ren, colx, scratch)
    val scap = buf_cap(scratch)
    val n =
        if igt(ren, rst) then
            doc_slice_buf(d, rst, ren, scratch, scap)
        else
            0
    val row_y = iadd(yy, imul(row, safe_lh))
    val is_rtl =
        if igt(n, 0) then
            ui_text_line_direction_code(f, scratch, n)
        else
            0
    val tw =
        if igt(n, 0) then
            font_width_buf(f, r, scratch, n)
        else
            0
    val () =
        if igt(n, 0) then (* the drawn width is not needed here *)
            seen_int(font_draw_buf(f, r, base_x, row_y, scratch, n, col_text()))
        else
            ()
    val ax =
        if igt(is_rtl, 0) then
            imax(colx, isub(base_x, 12))
        else
            iadd(base_x, tw)
in
    if ilt(iadd(row, 1), rows) then
        draw_wrap_arrow(f, r, ax, row_y, col_muted())
    else
        ()
end

fun plain_rows_m{nD1,tD1:nat}{i,n:int | i <= n} .<n-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    colx: int,
    yy: int,
    safe_lh: int,
    wc: int,
    row: int(i),
    rows: int(n),
    scratch: &Buf >> _
): void =
    if row < rows then let
        val () = plain_row_step(f, r, d, st, en, colx, yy, safe_lh, wc, row, rows, scratch)
    in
        plain_rows_m(f, r, d, st, en, colx, yy, safe_lh, wc, row + 1, rows, scratch)
    end else
        ()

fun plain_rows{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    colx: int,
    yy: int,
    safe_lh: int,
    wc: int,
    rows: int,
    scratch: &Buf >> _
): void = let
    val sr = airlock_int(rows)
in
    if sr >= 0 then
        plain_rows_m(f, r, d, st, en, colx, yy, safe_lh, wc, 0, sr, scratch)
    else
        ()
end

fun visual_measure_w{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    i0: int,
    p: int,
    f: !Font,
    r: !Rend,
    scratch: &Buf >> _
): int = let
    val scap = buf_cap(scratch)
    val n = doc_slice_buf(d, i0, p, scratch, scap)
in
    if igt(n, 0) then
        font_width_buf(f, r, scratch, n)
    else
        0
end

fun visual_fit_step{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    i0: int,
    lo: int,
    hi: int,
    max_w: int,
    f: !Font,
    r: !Rend,
    scratch: &Buf >> _
): int = let
    val count = doc_codepoints(d, lo, hi)
    val half = idiv(count, 2)
in
    if ile(half, 0) then (
        if igt(visual_measure_w(d, i0, hi, f, r, scratch), max_w) then (
            if ieq(lo, i0) then
                doc_advance_cps(d, i0, hi, 1)
            else
                lo
        ) else
            hi
    ) else let
        val mid = doc_advance_cps(d, lo, hi, half)
        val w = visual_measure_w(d, i0, mid, f, r, scratch)
    in
        if igt(w, max_w) then ~mid else mid
    end
end

fun visual_fit_fallback{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i0: int, lo: int, hi: int): int =
    if ieq(lo, i0) then
        doc_advance_cps(d, i0, hi, 1)
    else
        lo

(* Bisection on the byte interval [lo, hi]: a step that does not strictly
   shrink it (not produced by visual_fit_step) ends in the one-codepoint fallback. *)
fun visual_fit_prefix_m{nD1,tD1:nat}{l,h:int | l <= h} .<h-l>. (
    d: !DocOf(nD1, tD1),
    i0: int,
    lo: int(l),
    hi: int(h),
    max_w: int,
    f: !Font,
    r: !Rend,
    scratch: &Buf >> _
): int = let
    val res = airlock_int(visual_fit_step(d, i0, lo, hi, max_w, f, r, scratch))
in
    if res < 0 then let
        val nh = 0 - res
    in
        if nh >= lo then (
            if nh < hi then
                visual_fit_prefix_m(d, i0, lo, nh, max_w, f, r, scratch)
            else
                visual_fit_fallback(d, i0, lo, hi)
        ) else
            visual_fit_fallback(d, i0, lo, hi)
    end else if res = lo then
        res
    else if res = hi then
        res
    else if res > lo then (
        if res < hi then
            visual_fit_prefix_m(d, i0, res, hi, max_w, f, r, scratch)
        else
            visual_fit_fallback(d, i0, lo, hi)
    ) else
        visual_fit_fallback(d, i0, lo, hi)
end

fun visual_fit_prefix{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    i0: int,
    lo: int,
    hi: int,
    max_w: int,
    f: !Font,
    r: !Rend,
    scratch: &Buf >> _
): int = let
    val sl = airlock_int(lo)
    val sh = airlock_int(hi)
in
    if sl <= sh then
        visual_fit_prefix_m(d, i0, sl, sh, max_w, f, r, scratch)
    else
        visual_fit_fallback(d, i0, lo, hi)
end

fun plain_px_end{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    max_w: int,
    scratch: &Buf >> _
): int = let
    val width = visual_measure_w(d, st, en, f, r, scratch)
in
    if igt(width, max_w) then
        visual_fit_prefix(d, st, st, en, max_w, f, r, scratch)
    else
        en
end

fun plain_px_count_m{nD1,tD1:nat}{s,e:int | s <= e} .<e-s>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e),
    max_w: int,
    scratch: &Buf >> _,
    rows: int
): int =
    if st < en then let
        val next = plain_px_end(f, r, d, st, en, max_w, scratch)
    in
        plain_px_count_m(f, r, d, cursor_next(st, en, next), en, max_w, scratch, iadd(rows, 1))
    end else
        rows

fun plain_px_count{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    max_w: int,
    scratch: &Buf >> _,
    rows: int
): int = let
    val ss = airlock_int(st)
    val se = airlock_int(en)
in
    if ss <= se then
        plain_px_count_m(f, r, d, ss, se, max_w, scratch, rows)
    else
        rows
end

fun plain_px_draw_m{nD1,tD1:nat}{s,e:int | s <= e} .<e-s>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e),
    colx: int,
    yy: int,
    lh: int,
    max_w: int,
    row: int,
    scratch: &Buf >> _
): void =
    if st < en then let
        val next = plain_px_end(f, r, d, st, en, max_w, scratch)
        val base_x = row_base_pos(f, r, d, st, next, colx, scratch)
        val scap = buf_cap(scratch)
        val n = doc_slice_buf(d, st, next, scratch, scap)
        val tw =
            if igt(n, 0) then
                font_width_buf(f, r, scratch, n)
            else
                0
        val row_y = iadd(yy, imul(row, lh))
        val is_rtl =
            if igt(n, 0) then
                ui_text_line_direction_code(f, scratch, n)
            else
                0
        val ax =
            if igt(is_rtl, 0) then
                imax(colx, isub(base_x, 12))
            else
                iadd(base_x, tw)
        val () =
            if igt(n, 0) then (* the drawn width is not needed here *)
                seen_int(font_draw_buf(f, r, base_x, row_y, scratch, n, col_text()))
            else
                ()
        val () =
            if ilt(next, en) then
                draw_wrap_arrow(f, r, ax, row_y, col_muted())
            else
                ()
    in
        plain_px_draw_m(
            f,
            r,
            d,
            cursor_next(st, en, next),
            en,
            colx,
            yy,
            lh,
            max_w,
            iadd(row, 1),
            scratch
        )
    end else
        ()

fun plain_px_draw{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    colx: int,
    yy: int,
    lh: int,
    max_w: int,
    row: int,
    scratch: &Buf >> _
): void = let
    val ss = airlock_int(st)
    val se = airlock_int(en)
in
    if ss <= se then
        plain_px_draw_m(f, r, d, ss, se, colx, yy, lh, max_w, row, scratch)
    else
        ()
end

fun draw_single_plain_row{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    start: int,
    finish: int,
    colx: int,
    y: int,
    scratch: &Buf >> _
): void = let
    val capacity = buf_cap(scratch)
    val size = imin(isub(finish, start), capacity)
    val count =
        if igt(size, 0) then
            doc_slice_buf(d, start, iadd(start, size), scratch, capacity)
        else
            0
    val base = row_base_pos(f, r, d, start, finish, colx, scratch)
in
    if igt(count, 0) then (* the drawn width is not needed here *)
        seen_int(font_draw_buf(f, r, base, y, scratch, count, col_text()))
    else
        ()
end

fun draw_plain_line{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    li: int,
    nlines: int,
    colx: int,
    oy: int,
    safe_lh: int,
    scroll: int,
    scratch: &Buf >> _
): void = let
    val step = doc_line_step(d, li)
in
    if step <= 0 then
        ()
    else let
        val st = doc_line_start(d, li)
        val en0 =
            if ilt(iadd(li, 1), nlines) then
                doc_line_start(d, iadd(li, 1))
            else
                doc_text_len(d)
        val en =
            if igt(en0, st) andalso doc_byte_is(d, isub(en0, 1), CHAR_LF) then
                isub(en0, 1)
            else
                en0
        val cols = doc_codepoints(d, st, en)
        val wc = doc_get_wrap(d)
        val yy = isub(iadd(oy, doc_line_y(d, li)), scroll)
        val rows = (
            if wc > 0 andalso igt(cols, wc) then
                idiv(iadd(cols, isub(wc, 1)), wc)
            else
                1
        ): int
    in
        if rows <= 1 then
            draw_single_plain_row(f, r, d, st, en, colx, yy, scratch)
        else
            plain_rows(f, r, d, st, en, colx, yy, safe_lh, wc, rows, scratch)
    end
end

fun plain_lines_m{nD1,tD1:nat}{i,n:int | i <= n} .<n-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    li: int(i),
    li_end: int(n),
    nlines: int,
    colx: int,
    oy: int,
    safe_lh: int,
    scroll: int,
    scratch: &Buf >> _
): void =
    if li < li_end then let
        val () = draw_plain_line(f, r, d, li, nlines, colx, oy, safe_lh, scroll, scratch)
    in
        plain_lines_m(f, r, d, li + 1, li_end, nlines, colx, oy, safe_lh, scroll, scratch)
    end else
        ()

fun plain_lines{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    li: int,
    li_end: int,
    nlines: int,
    colx: int,
    oy: int,
    safe_lh: int,
    scroll: int,
    scratch: &Buf >> _
): void = let
    val si = airlock_int(li)
    val se = airlock_int(li_end)
in
    if si <= se then
        plain_lines_m(f, r, d, si, se, nlines, colx, oy, safe_lh, scroll, scratch)
    else
        ()
end

fun draw_plain_doc{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): void = let
    val nlines = doc_nlines(d)
    val safe_lh = if igt(lh, 0) then lh else 18
    (* clamp: the line before the first visible one does not exist when the view is within one line of the document top *)
    val li_start = imax(0, isub(line_at_y_fast(d, scroll, safe_lh), 1))
    val li_end = imin(nlines, iadd(line_at_y_fast(d, iadd(scroll, ph), safe_lh), 2))
    val () = (* unused parameter: the plain document is not clipped by width *) seen_int(pw)
in
    plain_lines(f, r, d, li_start, li_end, nlines, colx, oy, safe_lh, scroll, scratch)
end

fun count_before_m{nD1,tD1:nat}{p,a:int | p <= a} .<a-p>. (
    d: !DocOf(nD1, tD1),
    a: int(a),
    p: int(p),
    k0: int
): int =
    if p < a then
        count_before_m(
            d,
            a,
            p + 1,
            (
                if doc_byte_is(d, p, CHAR_LF) then
                    iadd(k0, 1)
                else
                    k0
            )
        )
    else
        k0

fun count_before{nD1,tD1:nat}(d: !DocOf(nD1, tD1), a: int, p: int, k0: int): int = let
    val sa = airlock_int(a)
    val sp = airlock_int(p)
in
    if sp <= sa then
        count_before_m(d, sa, sp, k0)
    else
        k0
end

implement font_arrow_w(f, r) = let
    var gm: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off}
    val () = font_glyph(f, r, 118, gm)
    val advance = airlock_int(gm.ax)
in
    if advance > 0 then advance else 8
end

implement arrow_pos_x(f, r, colx) = let
    val aw = font_arrow_w(f, r)
    val pad = imax(4, idiv(font_line_h(f), 4))
in
    isub(colx, iadd(aw, pad))
end

implement gutter_num_end_x(f, r, colx) = let
    val arr_x = arrow_pos_x(f, r, colx)
    val gap = imax(6, idiv(font_arrow_w(f, r), 2))
in
    isub(arr_x, gap)
end
