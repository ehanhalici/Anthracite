#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

fun context_bytes(slot: !OtSubstitutionContext): llint =
    case+ slot of
    | SubstitutionContextVacant() => 0LL
    | SubstitutionContext(p, limits) => let
            val+ OtContextProgram(info, domain, c) = p
            val+ OtCoverageCache(rows, n, i) = c
        in
            g0int2int_int_llint(n)
                * g0int2int_int_llint(g0uint2int_size_int(sizeof<OtCoverageInfo>))
                + 1024LL
        end

(* The slots are summed from the last down: the index only ever steps by a subtraction of two
   naturals, which cannot leave an int, and the order of a sum of sizes is immaterial. *)
fun contexts{n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtSubstitutionContexts(n, n),
    total: llint
): llint = let
    val+ OtSubstitutionContexts(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        total
    else let
        val at = left - 1
        var loan: OtSubstitutionContext = SubstitutionContextVacant()
        val () = array_exch_at<OtSubstitutionContext>(!rows, i2sz(at), loan)
        val next = total + context_bytes(loan)
        val () = array_exch_at<OtSubstitutionContext>(!rows, i2sz(at), loan)
        val () = ot_substitution_context_dispose(loan)
    in
        contexts(at, t, next)
    end
end

fun contexts_all{n:nat}(t: !OtSubstitutionContexts(n, n), total: llint): llint = let
    val+ OtSubstitutionContexts(pf, gc | rows, n, filled) = t
in
    contexts(n, t, total)
end

fun reverse{n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtReverseTables(n, n),
    total: llint
): llint = let
    val+ OtReverseTables(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        total
    else let
        val at = left - 1
        var loan: OtReverseSlot = ReverseSlotVacant()
        val () = ot_reverse_tables_exchange(t, at, loan)
        val next = total + ot_reverse_slot_bytes(loan)
        val () = ot_reverse_tables_exchange(t, at, loan)
        val () = ot_reverse_slot_dispose(loan)
    in
        reverse(at, t, next)
    end
end

fun reverse_all{n:nat}(t: !OtReverseTables(n, n), total: llint): llint = let
    val+ OtReverseTables(pf, gc | rows, n, filled) = t
in
    reverse(n, t, total)
end

fun descriptors(count: int): llint = 1024LL + g0int2int_int_llint(count) * 1024LL

implement ot_substitution_graph_entry_bytes(entry) =
    case+ entry of
    | SubstitutionGraphVacant() => 0LL
    | SubstitutionGraphSingle(h, t) => descriptors(h.count)
    | SubstitutionGraphMultiple(h, t) => descriptors(h.count)
    | SubstitutionGraphAlternate(h, t) => descriptors(h.count)
    | SubstitutionGraphLigature(h, t) => descriptors(h.count)
    | SubstitutionGraphReverse(h, t) => let
            val+ OtReverseLookup(info, glyphs, limits, rows) = t
        in
            reverse_all(rows, 1024LL)
        end
    | SubstitutionGraphContext(h, t) => contexts_all(t, 1024LL)
