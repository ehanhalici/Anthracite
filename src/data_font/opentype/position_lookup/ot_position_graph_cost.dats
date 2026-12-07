#include "data_font/opentype/position_lookup/ot_position_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

fun context_bytes(slot: !OtPositionContext): llint =
    case+ slot of
    | PositionContextVacant() => 0LL
    | PositionContext(p, limits) => let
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
    t: !OtPositionContexts(n, n),
    total: llint
): llint = let
    val+ OtPositionContexts(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        total
    else let
        val at = left - 1
        var loan: OtPositionContext = PositionContextVacant()
        val () = array_exch_at<OtPositionContext>(!rows, i2sz(at), loan)
        val next = total + context_bytes(loan)
        val () = array_exch_at<OtPositionContext>(!rows, i2sz(at), loan)
        val () = ot_position_context_dispose(loan)
    in
        contexts(at, t, next)
    end
end

fun contexts_all{n:nat}(t: !OtPositionContexts(n, n), total: llint): llint = let
    val+ OtPositionContexts(pf, gc | rows, n, filled) = t
in
    contexts(n, t, total)
end

fun direct{m,n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtPositionTables(m, n, n),
    total: llint
): llint = let
    val+ OtPositionTables(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        total
    else let
        val at = left - 1
        var loan: OtPositionPayloadOf(m) = PositionPayloadVacant()
        val () = array_exch_at<OtPositionPayloadOf(m)>(!rows, i2sz(at), loan)
        val next = total + ot_position_payload_bytes(loan) + 1024LL
        val () = array_exch_at<OtPositionPayloadOf(m)>(!rows, i2sz(at), loan)
        val () = ot_position_payload_dispose(loan)
    in
        direct(at, t, next)
    end
end

fun direct_all{m,n:nat}(t: !OtPositionTables(m, n, n), total: llint): llint = let
    val+ OtPositionTables(pf, gc | rows, n, filled) = t
in
    direct(n, t, total)
end

implement ot_position_graph_entry_bytes(entry) =
    case+ entry of
    | PositionGraphVacant() => 0LL
    | PositionGraphDirect(t) => let
            val+ OtPositionLookup(m, inner) = t
            val+ OtPositionLookupAt(h, a, glyphs, tables) = inner
        in
            direct_all(tables, 1024LL)
        end
    | PositionGraphContext(h, t) => contexts_all(t, 1024LL)
