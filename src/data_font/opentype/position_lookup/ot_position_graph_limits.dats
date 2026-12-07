#include "data_font/opentype/position_lookup/ot_position_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

implement ot_position_graph_limits(a, b) =
    @{back = imax(a.back, b.back), input = imax(a.input, b.input), look = imax(a.look, b.look)}

fun context_limits{m:int}(slot: !OtPositionContextOf(m)): OtContextLimits =
    case+ slot of
    | PositionContextVacant() => @{back = 0, input = 1, look = 0}
    | PositionContext(program, limits) => limits

(* The slots are folded from the last down (a maximum does not depend on the order). *)
fun contexts{m,n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtPositionContexts(m, n, n),
    limits: OtContextLimits
): OtContextLimits = let
    val+ OtPositionContexts(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        limits
    else let
        val at = left - 1
        var loan: OtPositionContextOf(m) = PositionContextVacant()
        val () = array_exch_at<OtPositionContextOf(m)>(!rows, i2sz(at), loan)
        val next = ot_position_graph_limits(limits, context_limits(loan))
        val () = array_exch_at<OtPositionContextOf(m)>(!rows, i2sz(at), loan)
        val () = ot_position_context_dispose(loan)
    in
        contexts(at, t, next)
    end
end

fun contexts_all{m,n:nat}(
    t: !OtPositionContexts(m, n, n),
    limits: OtContextLimits
): OtContextLimits = let
    val+ OtPositionContexts(pf, gc | rows, n, filled) = t
in
    contexts(n, t, limits)
end

implement ot_position_graph_entry_limits(entry) =
    case+ entry of
    | PositionGraphVacant() => @{back = 0, input = 1, look = 0}
    | PositionGraphDirect(t) => @{back = 0, input = 1, look = 0}
    | PositionGraphContext(h, t) => contexts_all(t, @{back = 0, input = 1, look = 0})
