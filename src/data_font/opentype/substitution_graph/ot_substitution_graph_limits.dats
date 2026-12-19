#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

implement ot_substitution_graph_limits(a, b) =
    @{back = max(a.back, b.back), input = max(a.input, b.input), look = max(a.look, b.look)}

fn context_limits{m:nat}(slot: !OtContextSlotOf(1, m)):<> OtContextLimits =
    case+ slot of
    | ContextSlotVacant() => @{back = 0, input = 1, look = 0}
    | ContextSlot(program, limits) => limits

(* The slots are folded from the last down (a maximum does not depend on the order). *)
fun contexts{m,n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtContextSlots(1, m, n, n),
    limits: OtContextLimits
):<1> OtContextLimits = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        limits
    else let
        val at = left - 1
        var loan: OtContextSlotOf(1, m) = ContextSlotVacant()
        val () = array_exch_at<OtContextSlotOf(1,m)>(!rows, i2sz(at), loan)
        val next = ot_substitution_graph_limits(limits, context_limits(loan))
        val () = array_exch_at<OtContextSlotOf(1,m)>(!rows, i2sz(at), loan)
        val () = ot_context_slot_dispose(loan)
    in
        contexts(at, t, next)
    end
end

fn contexts_all{m,n:nat}(
    t: !OtContextSlots(1, m, n, n),
    limits: OtContextLimits
):<1> OtContextLimits = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    contexts(n, t, limits)
end

implement ot_substitution_graph_entry_limits(entry) =
    case+ entry of
    | SubstitutionGraphVacant() => @{back = 0, input = 1, look = 0}
    | SubstitutionGraphSingle(h, t) => @{back = 0, input = 1, look = 0}
    | SubstitutionGraphMultiple(h, t) => @{back = 0, input = 1, look = 0}
    | SubstitutionGraphAlternate(h, t) => @{back = 0, input = 1, look = 0}
    | SubstitutionGraphLigature(h, t) => @{
            back = 0,
            input = max(1, ot_ligation_lookup_maximum_of(t)),
            look = 0
        }
    | SubstitutionGraphReverse(h, t) => let
            val+ OtReverseLookupAt(info, glyphs, limits, rows) = t
        in
            limits
        end
    | SubstitutionGraphContext(h, t) => contexts_all(t, @{back = 0, input = 1, look = 0})
