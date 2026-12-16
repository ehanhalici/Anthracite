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

(* The advance of a zero in the editor's face (zero_w). *)
fun zero_advance(f: !Font, r: !Rend): PxPos = let
    var gm: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off}
    val () = font_glyph(f, r, 48, gm)
in
    zero_w(f, gm.ax)
end

(* cols zero widths, at least 320: a product of an advance (at most PX_MAX) and at most
   TEXT_COLUMNS_MAX columns, which the bound of TextColumns keeps inside an int. *)
fun measure_cols_w(
    f: !Font,
    r: !Rend,
    cols: TextColumns
): [w:int | 320 <= w; w <= TEXT_COLUMNS_MAX * PX_MAX + 320] int(w) = let
    val (pf | span) = arith_mul_bounded{PX_MAX,TEXT_COLUMNS_MAX}(zero_advance(f, r), cols)
    prval () = arith_mul_nat_bound{PX_MAX,TEXT_COLUMNS_MAX}(pf)
in
    at_least(320, span)
end

implement editor_colw(f, r, ox, pw, cols) = let
    val min_left = editor_min_left(f, r, ox)
    val avail = imax(1, isub(iadd(ox, pw), iadd(min_left, 16)))
    val text_w = measure_cols_w(f, r, cols)
    val width = airlock_int(imin(text_w, avail))
in
    if width >= 0 then
        width
    else let
        val () = println!("event=editor_colw status=rejected reason=negative_width width=", width)
    in
        1
    end
end

(* The column's left edge for a text column colw wide: centred in the pane, kept right of the
   gutter and left of the pane's right edge. *)
fun editor_colx_of(f: !Font, r: !Rend, ox: int, pw: int, colw: int): int = let
    val min_left = editor_min_left(f, r, ox)
    val ideal_x = iadd(ox, idiv(isub(pw, colw), 2))
    val max_x = imax(min_left, isub(iadd(ox, pw), iadd(colw, 16)))
in
    imin(max_x, imax(min_left, ideal_x))
end

implement editor_colx(f, r, ox, pw, cols) =
    editor_colx_of(f, r, ox, pw, editor_colw(f, r, ox, pw, cols))

(* The text column a document was last laid out in (its rows' width), or the default column
   before its first layout. Clicks and the title read it, so they match what is drawn. *)
fun doc_text_colw{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    pw: int
): [w:nat] int(w) = let
    val laid = doc_visual_width(d)
in
    if laid > 0 then
        laid
    else
        editor_colw(f, r, ox, pw, TEXT_COLUMNS_DEFAULT)
end

fun doc_text_colx{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), ox: int, pw: int): int =
    editor_colx_of(f, r, ox, pw, doc_text_colw(f, r, d, ox, pw))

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

fun draw_view_styled{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    view: ReadView,
    style: FaceStyle,
    c: uint,
    scratch: &Buf >> _
): int =
    if visual_layout_refresh(f, r, d) then
        visual_draw_styled(
            f,
            r,
            d,
            a,
            b,
            view.column.x,
            view.y,
            view.scroll,
            view.lh,
            view.h,
            style,
            c,
            scratch
        )
    else
        0

fun draw_view_slice{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    view: ReadView,
    c: uint,
    scratch: &Buf >> _
): int =
    if visual_layout_refresh(f, r, d) then
        visual_draw_slice(
            f,
            r,
            d,
            a,
            b,
            view.column.x,
            view.y,
            view.scroll,
            view.lh,
            view.h,
            c,
            scratch
        )
    else
        0
