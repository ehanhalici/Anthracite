(* The coverage rasterizer of FreeType's unhinted grey path (freetype-2.14.3 src/smooth/ftgrays.c),
   step by step on proven integers: cells of cover and area (gray_set_cell, FT_INTEGRATE),
   straight lines across cells (gray_render_line, 64-bit variant), conic arcs by DDA
   (gray_render_conic), cubic arcs by bisection (gray_split_cubic, gray_render_cubic) and the
   sweep that turns the cells of a row into coverage bytes (gray_sweep). It draws the bytes
   FreeType draws, with two deliberate departures, both without effect on the faces we embed
   (their contours run clockwise, so every area is positive):
     - the fill rule takes the coverage of |area| >> 9 for either sign of the area, where FreeType
       takes ~(area >> 9) for a negative one (a pixel one level lighter on a counter-clockwise
       contour whose area is a multiple of 512);
     - areas and covers accumulate in 64 bits and stop at a bound no glyph reaches, where FreeType
       wraps 32-bit ints silently.

   The cells are held densely, one row of GRAY_ROW cells per scanline of the glyph box: the cell
   left of the box (FreeType's min_ex - 1) and the box's columns. A render leaves every cell it
   touched at zero again (the sweep clears what it reads), so the table is zero between renders. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"

(* Box sides: 1 .. 254 pixels (the atlas cell limit). *)
stadef GRAY_SIDE_MAX = 254
typedef GraySide = [n:int | 1 <= n; n <= GRAY_SIDE_MAX] int(n)

(* A row of cells: the cell left of the box, then the box's columns (at most 254 of 255). *)
stadef GRAY_ROW = 256
stadef GRAY_CELLS = 65024

(* An outline coordinate in 26.6 as the rasterizer takes it: held to 512 pixels either side of the
   glyph origin (outline26_of). *)
stadef OUTLINE_26_MAX = 32768
typedef Outline26 = [v:int | ~OUTLINE_26_MAX <= v; v <= OUTLINE_26_MAX] int(v)

(* The translation of an outline onto its box (64 times the pixel of the box corner). *)
stadef GRAY_ORIGIN_MAX = 65536
typedef GrayOrigin = [v:int | ~GRAY_ORIGIN_MAX <= v; v <= GRAY_ORIGIN_MAX] int(v)

(* A 26.6 coordinate relative to the box: an outline coordinate less its origin, or the middle of
   two of them. *)
stadef GRAY_26_MAX = 131072
typedef Gray26 = [v:int | ~GRAY_26_MAX <= v; v <= GRAY_26_MAX] int(v)

(* A subpixel coordinate (1/256 pixel, FreeType's PIXEL_BITS = 8): UPSCALE of a Gray26. *)
stadef GRAY_POS_MAX = 524288
typedef GrayPos = [v:int | ~GRAY_POS_MAX <= v; v <= GRAY_POS_MAX] int(v)

typedef GrayPoint = @{
    x = GrayPos,
    y = GrayPos
}

(* The accumulated cover and area of a cell. *)
stadef GRAY_COVER_MAX = 1073741824
stadef GRAY_AREA_MAX = 2305843009213693952
typedef GrayCover = [v:int | ~GRAY_COVER_MAX <= v; v <= GRAY_COVER_MAX] int(v)
typedef GrayArea = [v:int | ~GRAY_AREA_MAX <= v; v <= GRAY_AREA_MAX] llint(v)

typedef GrayCell = @{
    cover = GrayCover,
    area = GrayArea
}

vtypedef GrayCells = [l:addr] arrayptr(GrayCell, l, GRAY_CELLS)

(* The stack of cubic arcs under bisection (FreeType's bez_stack[16 * 3 + 1]). *)
stadef GRAY_ARCS = 49
vtypedef GrayArcs = [l:addr] arrayptr(GrayPoint, l, GRAY_ARCS)

(* The cell FT_INTEGRATE adds to: the index of a cell of the box rows, or ~1 for FreeType's null
   cell (a row outside the box, a column right of it). *)
typedef GrayCellIx = [c:int | ~1 <= c; c < GRAY_CELLS] int(c)

(* The raster of one glyph: its box w x h and FreeType's current position (ras.x, ras.y) and cell
   (ras.cell). *)
typedef GrayState = @{
    w = GraySide,
    h = GraySide,
    x = GrayPos,
    y = GrayPos,
    cell = GrayCellIx
}

(* A coordinate of the outline as the rasterizer takes it: an outline point past 512 pixels from
   the origin is held there (clamp: 5.3 em at the largest size, 96 px; FreeType refuses a bitmap
   wider than 10 em and no face we load comes near it). *)
fun outline26_of{v:int | I32_MIN <= v; v <= I32_MAX}(v: int(v)):<> Outline26

(* The scale of a face at a size (FreeType's x_scale and y_scale, FT_DivFix(64 px, units per
   em)): at most 96 px over 1 unit per em. *)
stadef FT_SCALE_MAX = 402661376
typedef FtScale = [s:nat | s <= FT_SCALE_MAX] llint(s)

(* A move of outline points in 26.6: a component offset at the size, a point match, the move that
   puts the left phantom point on the origin. *)
stadef OUTLINE_SHIFT_MAX = 2147483647
typedef OutlineShift = [v:int | ~OUTLINE_SHIFT_MAX <= v; v <= OUTLINE_SHIFT_MAX] int(v)

(* A font-unit coordinate at a scale (FT_MulFix(v, scale), TT_Process_Simple_Glyph), held like
   outline26_of. *)
fun outline26_scaled{v:int | I32_MIN <= v; v <= I32_MAX}(v: int(v), scale: FtScale):<> Outline26

(* A coordinate moved (a + d), held like outline26_of. *)
fun outline26_sum(a: OutlineShift, d: OutlineShift):<> Outline26

(* A 64-bit coordinate, held like outline26_of. *)
fun outline26_wide{v:int}(v: llint(v)):<> Outline26

(* A glyph's advance in 26.6 pixels as FreeType leaves it in advance.x after an unhinted load:
   pp2.x - pp1.x, each phantom point scaled on its own (ttgload.c, compute_glyph_metrics); at most
   2^30 - 1024, a whole-pixel advance below GLYPH_ADVANCE_MAX. *)
stadef ADVANCE26_MAX = 1073740800

macdef ADVANCE26_MAX_VALUE = 1073740800

typedef Advance26 = [v:nat | v <= ADVANCE26_MAX] int(v)

(* The advance with a synthetic bold's strength (at most 255) added. *)
typedef WeighedAdvance26 = [v:nat | v <= ADVANCE26_MAX + 255] int(v)

(* A 26.6 advance from a difference of scaled phantom points (or a scaled advance), held to
   0 .. ADVANCE26_MAX. *)
fun advance26_of{v:int}(v: llint(v)):<> Advance26

fun gray_cells_make():<1> GrayCells
fun gray_cells_free(cells: GrayCells):<1> void
fun gray_arcs_make():<1> GrayArcs
fun gray_arcs_free(arcs: GrayArcs):<1> void

(* A raster of a w x h box, at the origin, on the null cell. *)
fun gray_start(w: GraySide, h: GraySide):<> GrayState

(* What a cubic arc came to: drawn, or cut where its work bound (2^17 splits and lines, what 16
   levels of bisection take) ran out; no arc of the box comes near the bound, and the outline of a
   cut arc is refused. *)
datatype GrayArc =
      ArcDrawn
    | ArcCut

(* FreeType's gray_move_to, gray_line_to, gray_conic_to and gray_cubic_to, on 26.6 coordinates
   relative to the box. *)
fun gray_move_to(st: &GrayState >> _, x: Gray26, y: Gray26):<!wrt> void
fun gray_line_to(cells: !GrayCells, st: &GrayState >> _, x: Gray26, y: Gray26):<!wrt> void
fun gray_conic_to(
    cells: !GrayCells,
    st: &GrayState >> _,
    cx: Gray26,
    cy: Gray26,
    x: Gray26,
    y: Gray26
):<!wrt> void
fun gray_cubic_to(
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    c1x: Gray26,
    c1y: Gray26,
    c2x: Gray26,
    c2y: Gray26,
    x: Gray26,
    y: Gray26
):<!wrt> GrayArc

(* What the sweep does with the coverage of the cells: writes it into the atlas, or writes zeros
   there (an outline FreeType rejects draws nothing). Either way the cells are cleared. *)
datatype GraySweep =
      SweepDraw
    | SweepBlank

(* gray_sweep: the rows of the box, top row first, into the atlas box at (x0, y0) (row pitch
   1024); every byte of the box is written and every cell of the box rows is left at zero. *)
fun gray_sweep{x0,y0,w,h:nat | x0 + w <= 1024; y0 + h <= 1024; 1 <= w; w <= 254; 1 <= h; h <= 254}(
    cells: !GrayCells,
    mode: GraySweep,
    atlas: !BufN(1048576),
    x0: int(x0),
    y0: int(y0),
    w: int(w),
    h: int(h)
):<!wrt> void
