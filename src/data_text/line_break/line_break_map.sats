staload "foundation/arith.sats"
staload "data_text/line_break/line_types.sats"

(* A map of count boundaries for a count below SZ_MAX: the slot count count + 1 is proven. *)
fun line_breaks_sized{n:nat | n < SZ_MAX}(count: int(n)):<1> LineBreakMapOf(n)
(* Slot 0..count of a map of count boundaries: the byte column holds count + 1 bytes, so a slot proven
   at most count is a proven byte offset. *)
fun line_breaks_put_at{n,i:nat | i <= n}(
    map: !LineBreakMapOf(n),
    index: int(i),
    boundary: LineBreak
):<!wrt> void
fun line_break_at{n,i:nat | i <= n}(map: !LineBreakMapOf(n), index: int(i)):<1> LineBreak
(* The same for a slot that is data: @(false, BreakForbidden) outside 0..count; the caller tests
   the flag. *)
fun line_break_opt{n:nat}{i:int}(map: !LineBreakMapOf(n), index: int(i)):<1> @(bool, LineBreak)
fun line_break_count{n:nat}(map: !LineBreakMapOf(n)):<> int(n)
fun line_breaks_dispose(map: LineBreakMap):<1> void
