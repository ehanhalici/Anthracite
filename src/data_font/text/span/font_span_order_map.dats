#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/span/private/font_span_order.sats"

fun scalar_rows{p:int}{n,i,s:nat | i + n <= s; s <= SZ_MAX} .<n>. (
    left: int(n),
    map: !arrayptr(natLt(p), s),
    index: int(i),
    row: natLt(p)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = arrayptr_set_at<natLt(p)>(map, i2sz(index), row)
    in
        scalar_rows{p}(left - 1, map, index + 1, row)
    end

(* A part's scalar range comes from the items (naturals, start <= finish, by its type): compared once per part
   against the scalar count; a range past it is a broken partition (false), never written. *)
fn part_rows{p:int}{s:nat | s <= SZ_MAX}(
    part: FontSpanPart,
    map: !arrayptr(natLt(p), s),
    scalars: int(s),
    row: natLt(p)
):<!wrt> bool = let
    val a = part.start
    val b = part.finish
in
    if b <= scalars then let
        val () = scalar_rows{p}(b - a, map, a, row)
    in
        true
    end else
        false
end

fun rows{n,i,s:nat | i <= n; n <= SZ_MAX; s <= SZ_MAX} .<n-i>. (
    layout: !FontSpanLayoutOf(n),
    map: !arrayptr(natLt(n), s),
    scalars: int(s),
    index: int(i),
    total: int(n)
):<!wrt> bool =
    if index >= total then
        true
    else let
        val part = font_span_part_at(layout, index)
    in
        if part_rows{n}(part, map, scalars, index) then
            rows(layout, map, scalars, index + 1, total)
        else
            false
    end

implement font_span_order_map(layout, map, scalars) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
in
    rows(layout, map, scalars, 0, n)
end
