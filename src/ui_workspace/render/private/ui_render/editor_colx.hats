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
fn editor_gutter_w(f: !Font, r: !Rend):<1> PxSumPos = let
    val [a:int] aw = font_arrow_w(f, r)
    val pad = at_least(4, quotient(font_line_h(f), 4))
    prval () = half_le{a}()
    val gap = at_least(6, arith_ndiv(aw, 2))
    val min_gw = aw * 5 + (gap + (aw + pad))
    val gw = at_least(UI_GUTTER_WIDTH, min_gw)
in
    gw + 16
end

fn editor_min_left{o:nat | o <= PX_SUM_MAX}(
    f: !Font,
    r: !Rend,
    ox: int(o)
):<1> [m:int | o < m; m <= o + PX_SUM_MAX] int(m) = ox + editor_gutter_w(f, r)

(* The width of a zero: its glyph advance (below 2^24), or half the line height, at least 7, when
   the face has none. *)
fn zero_w(f: !Font, advance: GlyphAdvance):<1> PxPos =
    if advance > 0 then
        advance
    else let
        val [l:int] lh = font_line_h(f)
        prval () = half_le{l}()
    in
        at_least(7, arith_ndiv(lh, 2))
    end

(* The advance of a zero in the editor's face (zero_w). *)
fn zero_advance(f: !Font, r: !Rend):<1> PxPos = let
    var gm: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off}
    val () = font_glyph(f, r, 48, gm)
in
    zero_w(f, gm.ax)
end

(* cols zero widths, at least 320: a product of an advance (at most PX_MAX) and at most
   TEXT_COLUMNS_MAX columns, which the bound of TextColumns keeps inside an int. *)
fn measure_cols_w(
    f: !Font,
    r: !Rend,
    cols: TextColumns
):<1> [w:int | 320 <= w; w <= TEXT_COLUMNS_MAX * PX_MAX + 320] int(w) = let
    val (pf | span) = arith_mul_bounded{PX_MAX,TEXT_COLUMNS_MAX}(zero_advance(f, r), cols)
    prval () = arith_mul_nat_bound{PX_MAX,TEXT_COLUMNS_MAX}(pf)
in
    at_least(320, span)
end

implement editor_colw(f, r, ox, pw, cols) = let
    val room = pw - (editor_gutter_w(f, r) + 16)
    val text_w = measure_cols_w(f, r, cols)
in
    if room < 1 then
        1
    else if text_w < room then
        text_w
    else
        room
end

(* The column's left edge for a text column colw wide: centred in the pane, kept right of the
   gutter and left of the pane's right edge; at the gutter when the pane has no room for it. *)
fn editor_colx_of(f: !Font, r: !Rend, ox: PxSumNat, pw: Px, colw: Nat):<1> ColumnX = let
    val min_left = editor_min_left(f, r, ox)
    val last = ox + pw - 16
in
    if colw <= last - min_left then let
        val centred = ox + arith_ndiv(pw - colw, 2)
        val most = last - colw
        val x = (if centred < most then centred else most): [x:int |
            x <= PX_SUM_MAX + PX_MAX
        ] int(x)
    in
        if x > min_left then x else min_left
    end else
        min_left
end

implement editor_colx(f, r, ox, pw, cols) =
    editor_colx_of(f, r, ox, pw, editor_colw(f, r, ox, pw, cols))

(* The text column a document was last laid out in (its rows' width), or the default column
   before its first layout. Clicks and the title read it, so they match what is drawn. *)
fn doc_text_colw{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    pw: Px
):<1> PxNat = let
    val laid = doc_visual_width(d)
in
    if laid > 0 then
        laid
    else
        editor_colw(f, r, ox, pw, TEXT_COLUMNS_DEFAULT)
end

fn doc_text_colx{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    pw: Px
):<1> ColumnX = editor_colx_of(f, r, ox, pw, doc_text_colw(f, r, d, ox, pw))

fn arrow_revealed{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    y: WindowY,
    lh: WindowH,
    hovy: PxSum,
    viewmode: ViewMode
):<1> bool =
    if not(is_view_read(viewmode)) then
        true
    else if hovy >= y andalso hovy <= y + (lh - 1) then
        true
    else
        ieq(doc_line_of(d, doc_caret(d)), doc_line_of(d, doc_node_start_at(d, i)))

fn draw_arrow{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    colx: TextX,
    y: WindowY,
    lh: WindowH,
    hovy: PxSum,
    viewmode: ViewMode
):<1> void =
    if doc_is_foldable(d, i) andalso arrow_revealed(d, i, y, lh, hovy, viewmode) then let
        val folded = doc_node_collapsed_at(d, i)
        val arr = if is_on(folded) then ">" else "v"
        val acol =
            if is_on(folded) then
                col_accent_hi()
            else
                col_muted()
        val ax = arrow_pos_x(f, r, colx)
        (* arr is one byte: drawn with that known length; the drawn width is unused. *)
        val () = seen_int(font_draw(f, r, ax, y, c_str_ptr(arr), 1, acol))
    in
    end else
        ()

(* Where the view's document is painted. *)
fn read_place(view: ReadView):<> PaintPlace =
    @{x = view.column.x, y = view.y, scroll = view.scroll, h = view.h}

fn draw_view_styled{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: DocPos,
    b: DocPos,
    view: ReadView,
    style: FaceStyle,
    c: uint,
    scratch: &Buf >> _
):<1> RowPixels =
    if visual_layout_refresh(f, r, d) then
        visual_draw_styled(f, r, d, a, b, read_place(view), style, c, scratch)
    else
        0

fn draw_view_slice{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: DocPos,
    b: DocPos,
    view: ReadView,
    c: uint,
    scratch: &Buf >> _
):<1> RowPixels =
    if visual_layout_refresh(f, r, d) then
        visual_draw_slice(f, r, d, a, b, read_place(view), c, scratch)
    else
        0
