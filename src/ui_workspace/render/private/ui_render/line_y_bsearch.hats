staload "data_font/text/font_text_draw.sats"
staload "data_font/atlas/font_glyph.sats"

(* A line of the document (0 when it has at most one): below DOC_LINE_MAX. *)
fn line_at_y_fast{nD1,tD1:nat}{v:int}(
    d: !DocOf(nD1, tD1),
    docy: llint(v),
    lh: PxSumNat
):<1> [r:nat | r < DOC_LINE_MAX] int(r) = let
    val n = doc_nlines(d)
    val () = (* unused parameter: rows carry their own heights *) seen_int(lh)
in
    if n <= 1 then
        0
    else
        line_y_bsearch_m(d, docy, 0, n - 1, 0)
end

implement font_arrow_w(f, r) = let
    var gm: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off}
    val () = font_glyph(f, r, 118, gm)
    val advance = gm.ax
in
    if advance > 0 then advance else 8
end

(* The larger of a floor and a natural: at least both, at most their sum. *)
fn at_least{a,b:nat}(lo: int(a), v: int(b)):<> [m:int | a <= m; b <= m; m <= a + b] int(m) =
    if lo > v then lo else v

(* A window as narrow as a phone's (UI_NARROW_BELOW) has no room to leave blank beside a text that is read; the one that is
   written has its line numbers there. The window decides and not the pane, which may be as narrow in a wide window split
   in two. *)
fn text_at_edge(r: !Rend, view: ViewMode):<1> bool =
    is_view_read(view) andalso rend_width(r) < UI_NARROW_BELOW

(* The arrow's width and its pad left of the column: a sum of two metrics of the font. *)
fn arrow_reach(f: !Font, r: !Rend):<1> PxSumPos =
    font_arrow_w(f, r) + at_least(4, quotient(font_line_h(f), 4))

implement arrow_pos_x(f, r, colx) = colx - arrow_reach(f, r)

implement gutter_num_end_x(f, r, colx) = let
    val gap = at_least(6, quotient(font_arrow_w(f, r), 2))
in
    (* left of the arrow (arrow_pos_x) by the gap *)
    colx - arrow_reach(f, r) - gap
end
