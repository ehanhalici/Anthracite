#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/text/run/font_run.sats"

(* The pen and the extremes it reached, each a GlyphWalkSum of the k nodes still left: the walk
   visits at most SZ_MAX nodes of one 32-bit advance each, so every sum stays below 2^61. *)
typedef RunBounds(k:int) = @{
    x = GlyphWalkSum(k),
    y = GlyphWalkSum(k),
    minX = GlyphWalkSum(k),
    maxX = GlyphWalkSum(k),
    minY = GlyphWalkSum(k),
    maxY = GlyphWalkSum(k)
}

fn bounded(low: llint, high: llint):<> bool =
    low >= llint_sub(0LL, 2147483648LL) andalso high <= 2147483647LL

fn limits{k:nat | k <= SZ_MAX}(d: GlyphPositionDirection, b: RunBounds(k)):<> bool =
    case+ d of
    | PositionLTR() => bounded(b.minX, b.maxX) andalso bounded(b.minY, b.maxY)
    | PositionRTL() =>
        bounded(llint_sub(b.x, b.maxX), llint_sub(b.x, b.minX))
            andalso bounded(llint_sub(b.y, b.maxY), llint_sub(b.y, b.minY))

fn advance{k:pos | k <= SZ_MAX}(b: RunBounds(k), p: GlyphPosition):<> RunBounds(k - 1) = let
    val x: GlyphWalkSum(k - 1) = llint_add(b.x, llint_of_any_int(p.xAdvance))
    and y: GlyphWalkSum(k - 1) = llint_add(b.y, llint_of_any_int(p.yAdvance))
in
    @{
        x = x,
        y = y,
        minX = if x < b.minX then x else b.minX,
        maxX = if x > b.maxX then x else b.maxX,
        minY = if y < b.minY then y else b.minY,
        maxY = if y > b.maxY then y else b.maxY
    }
end

fn finish{k:nat | k <= SZ_MAX}(d: GlyphPositionDirection, b: RunBounds(k)):<1> FontRunExtent =
    if not(limits{k}(d, b)) then
        @{status = FontRunOverflow(), xAdvance = 0, yAdvance = 0}
    else
        @{status = FontRunReady(), xAdvance = airlock_i32(b.x), yAdvance = airlock_i32(b.y)}

fun sum{n:nat | n <= SZ_MAX} .<n>. (
    left: int(n),
    p: !GlyphPositioned(1),
    node: int,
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
