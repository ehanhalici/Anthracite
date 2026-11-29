staload "data_text/line_break/line_types.sats"

fun line_breaks_make{n:nat}(count: int(n)): LineBreakMapOf(n)
(* Slot 0..count of a map of count boundaries: the byte column holds count + 1 bytes, so a slot proven
   at most count is a proven byte offset. *)
fun line_breaks_put_at{n,i:nat | i <= n}(
    map: !LineBreakMapOf(n),
    index: int(i),
    boundary: LineBreak
): void
fun line_break_at{n,i:nat | i <= n}(map: !LineBreakMapOf(n), index: int(i)): LineBreak
(* The same for a slot that is data: false (nothing written) / @(false, BreakForbidden) outside 0..count;
   the caller tests the flag. *)
fun line_breaks_put_opt{n:nat}(map: !LineBreakMapOf(n), index: int, boundary: LineBreak): bool
fun line_break_opt{n:nat}(map: !LineBreakMapOf(n), index: int): @(bool, LineBreak)
fun line_break_count{n:nat}(map: !LineBreakMapOf(n)): int(n)
fun line_breaks_dispose(map: LineBreakMap): void
