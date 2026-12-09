#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"

implement font_span_part_at(layout, index) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    arrayptr_get_at<FontSpanPart>(rows, i2sz(index))
end

implement font_span_set_part_at(layout, index, row) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    arrayptr_set_at<FontSpanPart>(rows, i2sz(index), row)
end

(* The width is a natural number and the direction 0 or 1: both fields are typed, so they are read as they are. *)
implement font_span_width(layout) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    width
end

implement font_span_direction(layout) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    direction
end

fun total{m,n,i:nat | i + m <= n; n <= SZ_MAX} .<m>. (
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    sum: llint
): bool =
    if sum > 1073741760LL then
        false
    else if left = 0 then
        true
    else let
        val row = font_span_part_at(layout, index)
    in
        total(left - 1, layout, index + 1, sum + g0int2int_int_llint(row.width))
    end

implement font_span_total_fits(layout) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    total(n, layout, 0, 0LL)
end

implement font_span_dispose(layout) = let
    val+ ~FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
    val () = native_text_analysis_dispose(a)
    and () = native_text_items_dispose(items)
    val () = font_span_runs_dispose(runs)
    and () = mem_array_free(rows, i2sz(n))
in
    bufn_free(order)
end
