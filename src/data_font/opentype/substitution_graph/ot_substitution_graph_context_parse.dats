#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun slot{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    lookups: int,
    mode: OtContextMode,
    index: int
): OtSubstitutionContextRead(nb) =
    case+ ot_substitution_graph_child(b, h, index) of
    | ~ExtensionRejected(e) => SubContextSlotRejected(e)
    | ~ExtensionAccepted(child) =>
        case+ ot_context_parse_bound(b, child.span, glyphs, lookups, OtSubstitution(), mode) of
        | ~ContextBoundRejected(e) => SubContextSlotRejected(e)
        | ~ContextBoundAccepted(program) => let
                val limits = ot_context_limits_at(b, program)
            in
                SubContextSlotAccepted(SubstitutionContext(program, limits))
            end

(* The rows still to read (n) and those read (k) add up to the subtable count (total). *)
fun read{nb:nat}{total,n,k:nat | n + k == total} .<n>. (
    left: int(n),
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    lookups: int,
    mode: OtContextMode,
    xs: list_vt(OtSubstitutionContextOf(nb), k),
    total: int(total)
): OtSubstitutionContextTablesRead(nb) =
    if left = 0 then
        SubContextTablesAccepted(ot_substitution_contexts_make(xs, total))
    else
        case+ slot(b, h, glyphs, lookups, mode, left - 1) of
        | ~SubContextSlotRejected(e) => let
                val () = ot_substitution_context_list_dispose(xs)
            in
                SubContextTablesRejected(e)
            end
        | ~SubContextSlotAccepted(p) =>
            read(left - 1, b, h, glyphs, lookups, mode, list_vt_cons(p, xs), total)

implement ot_substitution_context_tables(b, h, glyphs, lookups, mode) = let
    val n = h.count
in
    read(n, b, h, glyphs, lookups, mode, list_vt_nil(), n)
end
