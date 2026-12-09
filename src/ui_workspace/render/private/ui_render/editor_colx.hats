staload "data_font/text/font_text_draw.sats"
staload "data_font/atlas/font_glyph.sats"

(* Twice the half of a natural is at most the natural: x = 2q + r with r >= 0 (prelude DIVMOD). *)
prfn half_le{x:nat}(): [2 * ndiv(x,2) <= x] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,2}()
    prval () = divmod_mul_elim(pdm)
in
end

(* The editor gutter right of the pane's left edge, up to the column's minimum left: the wider of
   the fixed gutter and room for five arrow widths, the gap (half an arrow, at least 6), the arrow
   and its pad, plus 16. A sum of screen coordinates from the font's metrics (an arrow advance and a
   line height, each at most PX_MAX). *)
fun editor_gutter_w(f: !Font, r: !Rend): PxSumPos = let
    val [a:int] aw = font_arrow_w(f, r)
    val pad = at_least(4, quotient(font_line_h(f), 4))
    prval () = half_le{a}()
    val gap = at_least(6, arith_ndiv(aw, 2))
    val min_gw = aw * 5 + (gap + (aw + pad))
    val gw = at_least(UI_GUTTER_WIDTH, min_gw)
in
    gw + 16
end

fun editor_min_left(f: !Font, r: !Rend, ox: int): int = iadd(ox, editor_gutter_w(f, r))

(* The width of a zero: its glyph advance (below 2^24), or half the line height, at least 7, when
   the face has none. *)
fun zero_w(f: !Font, advance: GlyphAdvance): PxPos =
    if advance > 0 then
        advance
    else let
        val [l:int] lh = font_line_h(f)
        prval () = half_le{l}()
    in
        at_least(7, arith_ndiv(lh, 2))
    end

(* Eighty zero widths, at least 320. *)
fun measure_80ch_w(f: !Font, r: !Rend): [w:int | 320 <= w; w <= 80 * PX_MAX + 320] int(w) = let
    var gm: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off}
    val () = font_glyph(f, r, 48, gm)
in
    at_least(320, zero_w(f, gm.ax) * 80)
end

implement editor_colw(f, r, ox, pw) = let
    val min_left = editor_min_left(f, r, ox)
    val avail = imax(1, isub(iadd(ox, pw), iadd(min_left, 16)))
    val ch80 = measure_80ch_w(f, r)
    val width = airlock_int(imin(ch80, avail))
in
    if width >= 0 then
        width
    else let
        val () = println!("event=editor_colw status=rejected reason=negative_width width=", width)
    in
        1
    end
end

implement editor_colx(f, r, ox, pw) = let
    val min_left = editor_min_left(f, r, ox)
    val colw = editor_colw(f, r, ox, pw)
    val ideal_x = iadd(ox, idiv(isub(pw, colw), 2))
    val max_x = imax(min_left, isub(iadd(ox, pw), iadd(colw, 16)))
in
    imin(max_x, imax(min_left, ideal_x))
end

fun arrow_revealed{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    y: int,
    lh: int,
    hovy: int,
    viewmode: ViewMode
): bool =
    if not(is_view_read(viewmode)) then
        true
    else if ige(hovy, y) andalso ilt(hovy, iadd(y, lh)) then
        true
    else
        ieq(doc_line_of(d, doc_caret(d)), doc_line_of(d, doc_node_start_at(d, i)))

fun draw_arrow{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    colx: int,
    y: int,
    lh: int,
    hovy: int,
    viewmode: ViewMode
): void =
    if doc_is_foldable(d, i) andalso arrow_revealed(d, i, y, lh, hovy, viewmode) then let
        val folded = doc_node_collapsed_at(d, i)
        val arr = if is_on(folded) then ">" else "v"
        val acol =
            if is_on(folded) then
                col_accent_hi()
            else
                col_muted()
        val ax = arrow_pos_x(f, r, colx)
        val () = draw_s(f, r, ax, y, arr, acol)
    in
    end else
        ()

fun pen_unpack_line(pl: int): int = if pl < 0 then ~1 else idiv(pl, 256)

fun pen_unpack_row(pl: int): int = if pl < 0 then 0 else imod(pl, 256)

fun pen_pack(line: int, row: int): int =
    if line < 0 then
        ~1
    else
        iadd(imul(line, 256), imin(255, row))

fun draw_view_slice{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: PxSumNat,
    ph: int,
    c: uint,
    scratch: &Buf >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): int =
    if visual_layout_refresh(f, r, d) then
        visual_draw_slice(f, r, d, a, b, colx, oy, scroll, lh, ph, c, scratch)
    else
        0
