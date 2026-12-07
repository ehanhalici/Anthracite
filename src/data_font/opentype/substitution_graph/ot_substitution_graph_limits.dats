#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

implement ot_substitution_graph_limits(a, b) =
    @{back = imax(a.back, b.back), input = imax(a.input, b.input), look = imax(a.look, b.look)}

fun context_limits(slot: !OtSubstitutionContext): OtContextLimits =
    case+ slot of
    | SubstitutionContextVacant() => @{back = 0, input = 1, look = 0}
    | SubstitutionContext(program, limits) => limits

(* The slots are folded from the last down (a maximum does not depend on the order). *)
fun contexts{n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtSubstitutionContexts(n, n),
    limits: OtContextLimits
): OtContextLimits = let
    val+ OtSubstitutionContexts(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        limits
    else let
        val at = left - 1
        var loan: OtSubstitutionContext = SubstitutionContextVacant()
        val () = array_exch_at<OtSubstitutionContext>(!rows, i2sz(at), loan)
        val next = ot_substitution_graph_limits(limits, context_limits(loan))
        val () = array_exch_at<OtSubstitutionContext>(!rows, i2sz(at), loan)
        val () = ot_substitution_context_dispose(loan)
    in
        contexts(at, t, next)
    end
end

fun contexts_all{n:nat}(
    t: !OtSubstitutionContexts(n, n),
    limits: OtContextLimits
): OtContextLimits = let
    val+ OtSubstitutionContexts(pf, gc | rows, n, filled) = t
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
            input = imax(1, ot_ligation_lookup_maximum(t)),
            look = 0
        }
    | SubstitutionGraphReverse(h, t) => let
            val+ OtReverseLookup(lm, inner) = t
            val+ OtReverseLookupAt(info, glyphs, limits, rows) = inner
        in
            limits
        end
    | SubstitutionGraphContext(h, t) => contexts_all(t, @{back = 0, input = 1, look = 0})
