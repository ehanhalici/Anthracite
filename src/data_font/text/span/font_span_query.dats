#include "data_font/text/span/font_span_internal.hats"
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

(* The width is written only by font_span_order after it checked the total is not negative, and the
   direction only by font_span_make after it checked the base is 0 or 1; the logged fallbacks below are
   unreachable for a layout that was accepted. *)
implement font_span_width(layout) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
    val w = airlock_int(width)
in
    if w >= 0 then
        w
    else let
        val () = println!("event=font_span_width status=rejected reason=negative_width")
    in
        0
    end
end

implement font_span_direction(layout) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
    val d = airlock_int(direction)
in
    if d = 0 then
        0
    else if d = 1 then
        1
    else let
        val () = println!("event=font_span_direction status=rejected reason=direction_not_0_or_1")
    in
        0
    end
end

fun total{m,n,i:nat | i + m <= n} .<m>. (
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    sum: llint
): Option_vt(int) =
    if sum > 2147483647LL then
        None_vt()
    else if left = 0 then
        Some_vt(airlock_i32(sum))
    else let
        val row = font_span_part_at(layout, index)
    in
        total(left - 1, layout, index + 1, sum + g0int2int_int_llint(row.width))
    end

implement font_span_total(layout) = let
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
