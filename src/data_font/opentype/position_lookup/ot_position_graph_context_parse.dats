#include "data_font/opentype/position_lookup/ot_position_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn slot{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    mode: OtContextMode,
    index: natLte(65535)
):<1> OtContextSlotRead(2, nb) =
    case+ ot_position_graph_child(b, h, index) of
    | ~ExtensionRejected(e) => ContextSlotRejected(e)
    | ~ExtensionAccepted(child) =>
        case+ ot_context_parse_bound(b, child.span, glyphs, lookups, OtPositioning(), mode) of
        | ~ContextBoundRejected(e) => ContextSlotRejected(e)
        | ~ContextBoundAccepted(program) => let
                val limits = ot_context_limits_at(b, program)
            in
                ContextSlotAccepted(ContextSlot(program, limits))
            end

(* The rows still to read (n) and those read (k) add up to the subtable count (total). *)
fun read{nb:nat}{total,n,k:nat | n + k == total; total <= 65535} .<n>. (
    left: int(n),
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    mode: OtContextMode,
    xs: list_vt(OtContextSlotOf(2, nb), k),
    total: int(total)
):<1> OtContextTablesRead(2, nb) =
    if left = 0 then
        ContextTablesAccepted(ot_context_slots_make(xs, total))
    else
        case+ slot(b, h, glyphs, lookups, mode, left - 1) of
        | ~ContextSlotRejected(e) => let
                val () = ot_context_slot_list_dispose(xs)
            in
                ContextTablesRejected(e)
            end
        | ~ContextSlotAccepted(p) =>
            read(left - 1, b, h, glyphs, lookups, mode, list_vt_cons(p, xs), total)

(* The lookup header stores the subtable count as a uint16 in its type: no narrowing here. *)
implement ot_position_context_tables(b, h, glyphs, lookups, mode) = let
    val n = h.count
in
    read(n, b, h, glyphs, lookups, mode, list_vt_nil(), n)
end
