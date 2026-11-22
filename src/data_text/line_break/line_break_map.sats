staload "data_text/line_break/line_types.sats"
fun line_breaks_make{n:nat}(count: int(n)): LineBreakMapOf(n)
(* Slot index 0..count; a slot outside it stops the process (one checked
   index, then a proven byte offset). *)
fun line_breaks_put(map: !LineBreakMap,index: int,boundary: LineBreak): void
fun line_break_at(map: !LineBreakMap,index: int): LineBreak
fun line_break_count(map: !LineBreakMap): int
fun line_breaks_dispose(map: LineBreakMap): void
