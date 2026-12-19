#include "data_font/opentype/position_lookup/ot_position_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

implement ot_position_graph_limits(a, b) =
    @{back = max(a.back, b.back), input = max(a.input, b.input), look = max(a.look, b.look)}

fn context_limits{m:int}(slot: !OtContextSlotOf(2, m)):<> OtContextLimits =
    case+ slot of
    | ContextSlotVacant() => @{back = 0, input = 1, look = 0}
    | ContextSlot(program, limits) => limits

(* The slots are folded from the last down (a maximum does not depend on the order). *)
fun contexts{m,n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtContextSlots(2, m, n, n),
    limits: OtContextLimits
):<1> OtContextLimits = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        limits
    else let
        val at = left - 1
        var loan: OtContextSlotOf(2, m) = ContextSlotVacant()
        val () = array_exch_at<OtContextSlotOf(2,m)>(!rows, i2sz(at), loan)
        val next = ot_position_graph_limits(limits, context_limits(loan))
        val () = array_exch_at<OtContextSlotOf(2,m)>(!rows, i2sz(at), loan)
        val () = ot_context_slot_dispose(loan)
    in
        contexts(at, t, next)
    end
end

fn contexts_all{m,n:nat}(
    t: !OtContextSlots(2, m, n, n),
    limits: OtContextLimits
):<1> OtContextLimits = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    contexts(n, t, limits)
end

implement ot_position_graph_entry_limits(entry) =
    case+ entry of
    | PositionGraphVacant() => @{back = 0, input = 1, look = 0}
    | PositionGraphDirect(t) => @{back = 0, input = 1, look = 0}
    | PositionGraphContext(h, t) => contexts_all(t, @{back = 0, input = 1, look = 0})
