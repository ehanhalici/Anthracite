(* The arithmetic of cpu_place.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "os/cstr.sats"
staload "gfx/draw_types.sats"
staload "gfx_cpu/cpu_place.sats"

implement box_is_empty(b) = b.x0 >= b.x1 orelse b.y0 >= b.y1

(* The end of a clip inside a window; the clip may lie beside it. *)
fn clip_last{s,e:nat | s <= DRAW_PLACE_MAX; e <= PX_MAX}{w:nat}(
    start: int(s),
    extent: int(e),
    w: int(w)
):<> [r:nat | r <= w] int(r) = min(start + extent, w)

implement box_of_clip(clip, w, h) = let
    val x1 = clip_last(clip.x, clip.width, w)
    val y1 = clip_last(clip.y, clip.height, h)
in
    @{x0 = min(clip.x, x1), y0 = min(clip.y, y1), x1 = x1, y1 = y1}
end

(* v, or the nearer end of lo .. hi. *)
fn held{lo,hi:int | lo <= hi}{v:int}(
    v: int(v),
    lo: int(lo),
    hi: int(hi)
):<> [r:int | lo <= r; r <= hi] int(r) = if v <= lo then lo else if v >= hi then hi else v

fn line_held{lo,hi:nat | lo <= hi; hi <= PX_MAX}{v:int}(
    v: llint(v),
    lo: int(lo),
    hi: int(hi)
):<> [r:int | lo <= r; r <= hi] int(r) =
    if v <= g1int2int_int_llint(lo) then
        lo
    else if v >= g1int2int_int_llint(hi) then
        hi
    else
        int_of_llint(v)

fn span_between{lo,hi:int}{a,b:int | lo <= a; a <= hi; lo <= b; b <= hi}(
    a: int(a),
    b: int(b)
):<> Span(lo, hi) =
    if a <= b then
        @{first = a, last = b}
    else
        @{first = b, last = a}

implement span_of_lines{lo,hi}(a, b, lo, hi) =
    span_between{lo,hi}(line_held(a, lo, hi), line_held(b, lo, hi))

(* Of the pixels whose centre lies on an edge itself: which side of the edge they are on. *)
datatype OnEdge =
    | OnEdgeAfter
    | OnEdgeBefore

(* The first pixel after an edge that is a number. With the edge at e / 256 it is the least p with
   256 p + 128 >= e, or > e when a centre on the edge is before it. *)
fn edge_pixel{lo,hi:int | lo <= hi}(
    e: float,
    on: OnEdge,
    lo: int(lo),
    hi: int(hi)
):<> [r:int | lo <= r; r <= hi] int(r) = let
    val at = n_floor(g0float2float_float_double(e) * 256.0 + 0.5)
    val up = (
        case+ on of
        | OnEdgeAfter() => 127.0
        | OnEdgeBefore() => 128.0
    ): double
in
    held(int_word(n_d2i(n_floor((at + up) / 256.0))), lo, hi)
end

fn span_of_edges{lo,hi:nat | lo <= hi}(
    a: float,
    b: float,
    on: OnEdge,
    lo: int(lo),
    hi: int(hi)
):<> Span(lo, hi) =
    if a <= b orelse b <= a then
        span_between{lo,hi}(edge_pixel(a, on, lo, hi), edge_pixel(b, on, lo, hi))
    else
        @{first = lo, last = lo}

implement columns_of_edges{lo,hi}(a, b, lo, hi) = span_of_edges{lo,hi}(a, b, OnEdgeAfter(), lo, hi)

implement rows_of_edges{lo,hi}(a, b, lo, hi) = span_of_edges{lo,hi}(a, b, OnEdgeBefore(), lo, hi)

(* A place or a step in texels: one farther than any texture, or no number, is held there. *)
macdef WALK_REACH = 16777216.0

fn walk_held(v: double):<> double =
    if v >= WALK_REACH then
        WALK_REACH
    else if v > ~WALK_REACH then
        v
    else
        ~WALK_REACH

macdef WALK_NEAR = 0.001953125

fn is_near(a: double, b: double):<> bool = a - b <= WALK_NEAR andalso b - a <= WALK_NEAR

implement walk_between(e0, e1, t0, t1, texels, first, last) = let
    val wide = n_i2d(texels)
    val step = (t1 - t0) * wide / (e1 - e0)
    val at = t0 * wide + (n_i2d(first) + 0.5 - e0) * step - 0.5
    val whole = n_floor(at + 0.5)
    val others = n_i2d(last - first - 1)
in
    if is_near(at, whole) andalso is_near(at + others * step, whole + others) then
        @{at = walk_held(whole), step = 1.0}
    else
        @{at = walk_held(at), step = walk_held(step)}
end

implement{} walk_at(k, n) = k.at + n_i2d(n) * k.step

implement{} texels_at{n}(at, n) =
    if at > 0.0 then let
        val k = int_of_llint(llint_of_any_int(n_d2i(at)))
        val share = g0int2uint_int_uint(n_d2i((at - n_i2d(k)) * 256.0 + 0.5))
    in
        if k < 0 then
            @{one = 0, two = 0, share = 0u}
        else if k < n - 1 then
            @{one = k, two = k + 1, share = share}
        else
            @{one = n - 1, two = n - 1, share = 0u}
    end else
        @{one = 0, two = 0, share = 0u}

implement walk_start(k, n, m) =
    if k.step = 1.0 andalso k.at = n_floor(k.at) then let
        val first = int_word(n_d2i(k.at))
    in
        if first < 0 then
            ~1
        else if first <= m - n then
            first
        else
            ~1
    end else
        ~1
