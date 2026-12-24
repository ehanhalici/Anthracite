(* Which pixels something covers, and which texels lie under them.

   A pixel is covered when its centre is. A centre that lies on an edge itself goes where OpenGL puts
   it: to the box on the right of the edge, and to the box above it (OpenGL counts its rows from the
   bottom). So two boxes that share an edge paint every pixel once. An edge that is no whole number is
   first moved to the nearest 1/256 of a pixel, as a graphics card does. *)
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"

(* The pixels x0 <= x < x1 of the rows y0 <= y < y1 of a window. *)
stadef BOX(x0:int,y0:int,x1:int,y1:int) =
    0 <= x0 && x0 <= x1 && x1 <= PX_MAX && 0 <= y0 && y0 <= y1 && y1 <= PX_MAX

typedef PixelBoxAt(x0:int,y0:int,x1:int,y1:int) = @{
    x0 = int(x0),
    y0 = int(y0),
    x1 = int(x1),
    y1 = int(y1)
}

typedef PixelBox = [x0,y0,x1,y1:int | BOX(x0,y0,x1,y1)] PixelBoxAt(x0, y0, x1, y1)

fun box_is_empty(b: PixelBox):<> bool
(* The clip as the pixels it leaves of a window of w x h. *)
fun box_of_clip(clip: RenderClipBox, w: PxPos, h: PxPos):<> PixelBox

(* first <= p < last inside lo .. hi. *)
typedef Span(lo:int,hi:int) = [a,b:int | lo <= a; a <= b; b <= hi] @{
    first = int(a),
    last = int(b)
}

(* The pixels of lo .. hi between two pixel lines, in either order. *)
fun span_of_lines{lo,hi:nat | lo <= hi; hi <= PX_MAX}{a,b:int}(
    a: llint(a),
    b: llint(b),
    lo: int(lo),
    hi: int(hi)
):<> Span(lo, hi)
(* The columns between two edges, and the rows; none when an edge is not a number. *)
fun columns_of_edges{lo,hi:nat | lo <= hi; hi <= PX_MAX}(
    a: float,
    b: float,
    lo: int(lo),
    hi: int(hi)
):<> Span(lo, hi)
fun rows_of_edges{lo,hi:nat | lo <= hi; hi <= PX_MAX}(
    a: float,
    b: float,
    lo: int(lo),
    hi: int(hi)
):<> Span(lo, hi)

(* A walk along the texels of a row or a column of a texture, one step a pixel: where the centre of a
   pixel falls between the centres of two texels, the first texel's being 0. *)
typedef Walk = @{
    at = double,
    step = double
}

(* The walk of the pixels first .. last between the edges e0 and e1, over which the shares t0 to t1 of
   texels texels are spread. A walk that stays within 1/512 of whole texels takes exactly those. *)
fun walk_between{a,b:nat | a < b; b <= PX_MAX}(
    e0: double,
    e1: double,
    t0: double,
    t1: double,
    texels: PxPos,
    first: int(a),
    last: int(b)
):<> Walk
(* Where the pixel n steps on falls. *)
fun{} walk_at{n:nat}(k: Walk, n: int(n)):<> double

(* The two texels of n around a place and the share of the second one, of TEXEL_SHARES: a place beyond
   the first or the last texel takes that one, as OpenGL clamps to the edge. *)
macdef TEXEL_SHARES = 256u

typedef TexelPair(n:int) = [i,j:nat | i < n; j < n] @{
    one = int(i),
    two = int(j),
    share = uint
}

fun{} texels_at{n:pos | n <= PX_MAX}(at: double, n: int(n)):<> TexelPair(n)

(* The first texel of a walk of n pixels that takes whole texels one after another, all of them among
   the m there are; ~1 for any other walk. *)
fun walk_start{n,m:pos | n <= PX_MAX; m <= PX_MAX}(
    k: Walk,
    n: int(n),
    m: int(m)
):<> [s:int | s == ~1 || (0 <= s && s + n <= m)] int(s)
