#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/text/run/font_run.sats"

(* The pen and the extremes it reached, each a GlyphWalkSum of the k nodes still left: the walk
   visits at most SZ_MAX nodes of one 32-bit advance each, so every sum stays below 2^61. The pen
   starts at 0 and the extremes take it in, so the least is at most 0 and the pen, the greatest at
   least both. *)
typedef RunBounds(k:int) = [x,lx,hx,y,ly,hy:int |
    ~GLYPH_WALK_SUM(k) <= lx;
    lx <= x;
    x <= hx;
    hx <= GLYPH_WALK_SUM(k);
    lx <= 0;
    0 <= hx;
    ~GLYPH_WALK_SUM(k) <= ly;
    ly <= y;
    y <= hy;
    hy <= GLYPH_WALK_SUM(k);
    ly <= 0;
    0 <= hy
] @{
    x = llint(x),
    y = llint(y),
    minX = llint(lx),
    maxX = llint(hx),
    minY = llint(ly),
    maxY = llint(hy)
}

(* Both ends inside the int range. *)
fn within{l,h:int}(low: llint(l), high: llint(h)):<> bool(I32_MIN <= l && h <= I32_MAX) =
    if low >= llint_sub(0LL, 2147483648LL) then
        high <= 2147483647LL
    else
        false

fn lower{a,b:int}(a: llint(a), b: llint(b)):<> llint(min(a, b)) = if a < b then a else b

fn upper{a,b:int}(a: llint(a), b: llint(b)):<> llint(max(a, b)) = if a > b then a else b

fn advance{k:pos | k <= SZ_MAX}(b: RunBounds(k), p: GlyphPosition):<> RunBounds(k - 1) = let
    val x = llint_add(b.x, llint_of_any_int(p.xAdvance))
    and y = llint_add(b.y, llint_of_any_int(p.yAdvance))
in
    @{
        x = x,
        y = y,
        minX = lower(x, b.minX),
        maxX = upper(x, b.maxX),
        minY = lower(y, b.minY),
        maxY = upper(y, b.maxY)
    }
end

fn overflowed():<> FontRunExtent = @{status = FontRunOverflow(), xAdvance = 0, yAdvance = 0}

(* Left to right the extremes lie inside the int range, right to left the extents behind the pen
   (pen minus greatest, pen minus least) do; either way the pen, between the extremes and taking in
   0, is an int. *)
fn finish{k:nat | k <= SZ_MAX}(d: GlyphPositionDirection, b: RunBounds(k)):<1> FontRunExtent =
    case+ d of
    | PositionLTR() =>
        if within(b.minX, b.maxX) then
            if within(b.minY, b.maxY) then
                @{
                    status = FontRunReady(),
                    xAdvance = int_of_llint(b.x),
                    yAdvance = int_of_llint(b.y)
                }
            else
                overflowed()
        else
            overflowed()
    | PositionRTL() =>
        if within(llint_sub(b.x, b.maxX), llint_sub(b.x, b.minX)) then
            if within(llint_sub(b.y, b.maxY), llint_sub(b.y, b.minY)) then
                @{
                    status = FontRunReady(),
                    xAdvance = int_of_llint(b.x),
                    yAdvance = int_of_llint(b.y)
                }
            else
                overflowed()
        else
            overflowed()

fun sum{n:nat | n <= SZ_MAX} .<n>. (
    left: int(n),
    p: !GlyphPositioned(1),
    node: GlyphLinkId,
    b: RunBounds(n)
):<1> FontRunExtent =
    if left = 0 then (
        if ieq(node, ~1) then
            finish{n}(glyph_position_direction(p), b)
        else
            @{status = FontRunGraph(), xAdvance = 0, yAdvance = 0}
    ) else let
        val v = glyph_position_query(p, node)
    in
        case+ v.kind of
        | GlyphMissing() => @{status = FontRunGraph(), xAdvance = 0, yAdvance = 0}
        | GlyphPresent() => sum(left - 1, p, v.links.next, advance{n}(b, v.position))
    end

implement font_run_measure(p) = let
    val meta = glyph_position_meta(p)
    val live = meta.live
in
    sum(live, p, meta.head, @{x = 0LL, y = 0LL, minX = 0LL, maxX = 0LL, minY = 0LL, maxY = 0LL})
end
