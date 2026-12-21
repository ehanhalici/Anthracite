(* An outline as FreeType's grey renderer takes it apart (freetype-2.14.3): its pixel box
   (ft_glyphslot_preset_bitmap, src/base/ftobjs.c, FT_RENDER_MODE_NORMAL) and its contours as
   lines and arcs for the coverage rasterizer (FT_Outline_Decompose, src/base/ftoutln.c).

   The outline is read where the loader leaves it: x and y of point i as 32-bit words i of xs and
   ys (26.6 pixels, y up), its tag as byte i of tags (FreeType's FT_CURVE_TAG: 1 on the curve,
   0 a conic control point, 2 or 3 a cubic one) and the last point of contour c as word c of
   ends. *)
staload "mem.sats"
staload "data_font/raster/font_gray.sats"

stadef OUTLINE_POINTS = 8192
stadef OUTLINE_CONTOURS = 512

(* The pixel box of an outline: its left column and top row (bitmap_left, bitmap_top) and its
   size, each side at most GRAY_SIDE_MAX (a wider outline is cut at its right or bottom: clamp, an
   outline 254 pixels wide is 2.6 em at the largest size, 96 px). A box without area draws
   nothing. *)
typedef PixelBox = @{
    left = [v:int | ~513 <= v; v <= 513] int(v),
    top = [v:int | ~513 <= v; v <= 513] int(v),
    w = [v:nat | v <= GRAY_SIDE_MAX] int(v),
    h = [v:nat | v <= GRAY_SIDE_MAX] int(v)
}

fun outline_pixel_box{np:nat | np <= OUTLINE_POINTS}(
    xs: !BufN(32768),
    ys: !BufN(32768),
    npts: int(np)
):<> PixelBox

(* The translation that moves the box's bottom-left corner to the origin (ft_smooth_render). *)
fun box_origin_x(b: PixelBox):<> GrayOrigin
fun box_origin_y(b: PixelBox):<> GrayOrigin

(* What FT_Outline_Decompose made of the contours: all drawn, or an outline it refuses (a contour
   that ends before it starts, starts on a cubic control point or has a lone one, a conic arc
   followed by a cubic control point, a last point past the outline). A refused outline may have
   left cells behind; the caller sweeps them blank. *)
datatype Decomposed =
      DecomposeDrawn
    | DecomposeInvalid

(* The contours of the outline, translated by (ox, oy), drawn into the raster st. *)
fun outline_decompose{np:nat | np <= OUTLINE_POINTS}{nc:nat | nc <= OUTLINE_CONTOURS}(
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    xs: !BufN(32768),
    ys: !BufN(32768),
    tags: !BufN(8192),
    ends: !BufN(2048),
    npts: int(np),
    ncont: int(nc),
    ox: GrayOrigin,
    oy: GrayOrigin
):<!wrt> Decomposed
