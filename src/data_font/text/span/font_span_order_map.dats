#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/span/private/font_span_order.sats"

fun scalar_rows{n,i,c:nat | 4 * (i + n) <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    map: !BufN(c),
    index: int(i),
    row: int
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set32(map, index, row)
    in
        scalar_rows(left - 1, map, index + 1, row)
    end

(* A part's scalar range comes from the items: parsed once per part against the scalar count; a range
   past it is a broken partition (false), never written. *)
fun part_rows{s,c:nat | 4 * s <= c; c <= SZ_MAX}(
    part: FontSpanPart,
    map: !BufN(c),
    scalars: int(s),
    row: int
): bool = let
    val a = airlock_int(part.start)
    val b = airlock_int(part.finish)
in
    if a >= 0 then (
        if a <= b then (
            if b <= scalars then let
                val () = scalar_rows(b - a, map, a, row)
            in
                true
            end else
                false
        ) else
            false
    ) else
        false
end

fun rows{n,i,s,c:nat | i <= n; n <= SZ_MAX; 4 * s <= c; c <= SZ_MAX} .<n-i>. (
    layout: !FontSpanLayoutOf(n),
    map: !BufN(c),
    scalars: int(s),
    index: int(i),
    total: int(n)
): bool =
    if index >= total then
        true
    else let
        val part = font_span_part_at(layout, index)
    in
        if part_rows(part, map, scalars, index) then
            rows(layout, map, scalars, index + 1, total)
        else
            false
    end

implement font_span_order_map(layout, map, seen, scalars) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
in
    rows(layout, map, scalars, 0, n)
end
