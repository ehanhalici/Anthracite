#include "data_font/opentype/position_lookup/ot_position_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload _ = "foundation/mem_bytes.dats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

(* Every charge is a natural count of elements of a fixed size (foundation/mem_bytes.sats): no sum
   comes near MEM_BYTES_MAX. *)
fn context_bytes{m:int}(slot: !OtContextSlotOf(2, m)):<> MemBytes =
    case+ slot of
    | ContextSlotVacant() => 0LL
    | ContextSlot(p, limits) => let
            val+ OtContextProgramAt(info, domain, c) = p
            val+ OtCoverageCache(rows, n, i) = c
        in
            mem_bytes_add(mem_bytes_array(n, sizeof<OtCoverageInfo>), 1024LL)
        end

(* The slots are summed from the last down: the index only ever steps by a subtraction of two
   naturals, which cannot leave an int, and the order of a sum of sizes is immaterial. *)
fun contexts{m,n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtContextSlots(2, m, n, n),
    total: MemBytes
):<1> MemBytes = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        total
    else let
        val at = left - 1
        var loan: OtContextSlotOf(2, m) = ContextSlotVacant()
        val () = array_exch_at<OtContextSlotOf(2,m)>(!rows, i2sz(at), loan)
        val next = mem_bytes_add(total, context_bytes(loan))
        val () = array_exch_at<OtContextSlotOf(2,m)>(!rows, i2sz(at), loan)
        val () = ot_context_slot_dispose(loan)
    in
        contexts(at, t, next)
    end
end

fn contexts_all{m,n:nat}(t: !OtContextSlots(2, m, n, n), total: MemBytes):<1> MemBytes = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    contexts(n, t, total)
end

fun direct{m,n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtPositionTables(m, n, n),
    total: MemBytes
):<1> MemBytes = let
    val+ OtPositionTables(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        total
    else let
        val at = left - 1
        var loan: OtPositionPayloadOf(m) = PositionPayloadVacant()
        val () = array_exch_at<OtPositionPayloadOf(m)>(!rows, i2sz(at), loan)
        val next = mem_bytes_add(mem_bytes_add(total, ot_position_payload_bytes(loan)), 1024LL)
        val () = array_exch_at<OtPositionPayloadOf(m)>(!rows, i2sz(at), loan)
        val () = ot_position_payload_dispose(loan)
    in
        direct(at, t, next)
    end
end

fn direct_all{m,n:nat}(t: !OtPositionTables(m, n, n), total: MemBytes):<1> MemBytes = let
    val+ OtPositionTables(pf, gc | rows, n, filled) = t
in
    direct(n, t, total)
end

implement ot_position_graph_entry_bytes(entry) =
    case+ entry of
    | PositionGraphVacant() => 0LL
    | PositionGraphDirect(t) => let
            val+ OtPositionLookupAt(h, a, glyphs, tables) = t
        in
            direct_all(tables, 1024LL)
        end
    | PositionGraphContext(h, t) => contexts_all(t, 1024LL)
