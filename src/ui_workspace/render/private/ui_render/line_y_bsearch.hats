staload "data_font/text/font_text_draw.sats"
staload "data_font/atlas/font_glyph.sats"

(* A line of the document (0 when it has at most one): below DOC_LINE_MAX. *)
fun line_at_y_fast{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    docy: int,
    lh: PxSumNat
): [r:nat | r < DOC_LINE_MAX] int(r) = let
    val n = doc_nlines(d)
    val () = (* unused parameter: rows carry their own heights *) seen_int(lh)
in
    if n <= 1 then
        0
    else
        line_y_bsearch_m(d, docy, 0, n - 1, 0)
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
    last: int,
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
    if ilt(row, last) then
        draw_wrap_arrow(f, r, ax, row_y, col_muted())
    else
        ()
end

(* Rows 0..last of a wrapped line; the row drawn is last - left: the walk counts the rows left
   down (measure left). *)
fun plain_rows_m{nD1,tD1:nat}{l,n:nat | l <= n} .<l>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    colx: int,
    yy: int,
    safe_lh: int,
    wc: int,
    left: int(l),
    last: int(n),
    scratch: &Buf >> _
): void = let
    val () = plain_row_step(f, r, d, st, en, colx, yy, safe_lh, wc, last - left, last, scratch)
in
    if left > 0 then
        plain_rows_m(f, r, d, st, en, colx, yy, safe_lh, wc, left - 1, last, scratch)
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
        val [c:int] cols = doc_codepoints(d, st, en)
        val [w:int] wc = doc_get_wrap(d)
        val yy = isub(iadd(oy, doc_line_y(d, li)), scroll)
    in
        if cols > wc then let
            (* ceil(cols / wc) rows: the last is (cols - 1) / wc *)
            prval () = quotient_le{c - 1,w}()
            val last = (cols - 1) / wc
        in
            plain_rows_m(f, r, d, st, en, colx, yy, safe_lh, wc, last, last, scratch)
        end else
            draw_single_plain_row(f, r, d, st, en, colx, yy, scratch)
    end
end

fun plain_lines_m{nD1,tD1:nat}{i:nat}{n:int | i <= n; n <= DOC_LINE_MAX} .<n-i>. (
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

fun draw_plain_doc{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    scratch: &Buf >> _
): void = let
    val nlines = doc_nlines(d)
    val safe_lh = if igt(lh, 0) then lh else 18
    (* clamp: the line before the first visible one does not exist when the view is within one line of the document top *)
    val first = line_at_y_fast(d, scroll, safe_lh)
    val li_start = (if first > 0 then first - 1 else 0): [k:nat | k < DOC_LINE_MAX] int(k)
    val past = line_at_y_fast(d, iadd(scroll, ph), safe_lh) + 2
    val li_end = (if nlines < past then nlines else past): [k:nat | k <= DOC_LINE_MAX] int(k)
    val () = (* unused parameter: the plain document is not clipped by width *) seen_int(pw)
in
    if li_start <= li_end then
        plain_lines_m(f, r, d, li_start, li_end, nlines, colx, oy, safe_lh, scroll, scratch)
    else
        ()
end

implement font_arrow_w(f, r) = let
    var gm: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off}
    val () = font_glyph(f, r, 118, gm)
    val advance = gm.ax
in
    if advance > 0 then advance else 8
end

(* The larger of a floor and a natural: at least both, at most their sum. *)
fun at_least{a,b:nat}(lo: int(a), v: int(b)): [m:int | a <= m; b <= m; m <= a + b] int(m) =
    if lo > v then lo else v

(* The arrow's width and its pad left of the column: a sum of two metrics of the font. *)
fun arrow_reach(f: !Font, r: !Rend): PxSumPos =
    font_arrow_w(f, r) + at_least(4, quotient(font_line_h(f), 4))

implement arrow_pos_x(f, r, colx) = isub(colx, arrow_reach(f, r))

implement gutter_num_end_x(f, r, colx) = let
    val arr_x = arrow_pos_x(f, r, colx)
    val gap = at_least(6, quotient(font_arrow_w(f, r), 2))
in
    isub(arr_x, gap)
end
