#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"

(* A tab stop is four times the width of a space and must be a width: the largest space is SPAN_WIDTH_MAX / 4. *)
macdef TAB_WIDTH_MAX = 268435440

(* The pen is a width (the parts before the tab), so the tab reaches the next stop: stop minus the pen's
   remainder, between 1 and stop. *)
implement font_span_tab_place(layout, index, pen) = let
    val part = font_span_part_at(layout, index)
    val space = part.width
in
    if space <= 0 then
        Some_vt(SpanShaping())
    else if space > TAB_WIDTH_MAX then
        Some_vt(SpanOverflow())
    else let
        val stop = space * 4
        val width = stop - pen % stop
        val placed: FontSpanPart = @{
            kind = SpanTabPart(),
            start = part.start,
            finish = part.finish,
            sourceStart = part.sourceStart,
            sourceEnd = part.sourceEnd,
            level = part.level,
            width = width,
            x = 0
        }
        val () = font_span_set_part_at(layout, index, placed)
    in
        None_vt()
    end
end
