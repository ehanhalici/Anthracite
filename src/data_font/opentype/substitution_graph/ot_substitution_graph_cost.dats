#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload _ = "foundation/mem_bytes.dats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

(* Every charge is a natural count of elements of a fixed size (foundation/mem_bytes.sats): no sum
   comes near MEM_BYTES_MAX. *)
fn context_bytes{m:nat}(slot: !OtContextSlotOf(1, m)):<> MemBytes =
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
    t: !OtContextSlots(1, m, n, n),
    total: MemBytes
):<1> MemBytes = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        total
    else let
        val at = left - 1
        var loan: OtContextSlotOf(1, m) = ContextSlotVacant()
        val () = array_exch_at<OtContextSlotOf(1,m)>(!rows, i2sz(at), loan)
        val next = mem_bytes_add(total, context_bytes(loan))
        val () = array_exch_at<OtContextSlotOf(1,m)>(!rows, i2sz(at), loan)
        val () = ot_context_slot_dispose(loan)
    in
        contexts(at, t, next)
    end
end

fn contexts_all{m,n:nat}(t: !OtContextSlots(1, m, n, n), total: MemBytes):<1> MemBytes = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    contexts(n, t, total)
end

fun reverse{m,n,i:nat | i <= n} .<i>. (
    left: int(i),
    t: !OtReverseSlots(m, n),
    total: MemBytes
):<1> MemBytes =
    if left = 0 then
        total
    else let
        val at = left - 1
        var loan: OtReverseSlotOf(m) = ReverseSlotVacantAt()
        val () = ot_reverse_slots_exchange(t, at, loan)
        val next = mem_bytes_add(total, ot_reverse_slot_of_bytes(loan))
        val () = ot_reverse_slots_exchange(t, at, loan)
        val () = ot_reverse_slot_of_dispose(loan)
    in
        reverse(at, t, next)
    end

fn reverse_all{m,n:nat}(t: !OtReverseSlots(m, n), total: MemBytes):<1> MemBytes = let
    val+ OtReverseSlots(pf, gc | rows, n) = t
in
    reverse(n, t, total)
end

fn descriptors(count: natLte(65535)):<> MemBytes =
    llint_add(1024LL, llint_mul(g1int2int_int_llint(count), 1024LL))

implement ot_substitution_graph_entry_bytes(entry) =
    case+ entry of
    | SubstitutionGraphVacant() => 0LL
    | SubstitutionGraphSingle(h, t) => descriptors(h.count)
    | SubstitutionGraphMultiple(h, t) => descriptors(h.count)
    | SubstitutionGraphAlternate(h, t) => descriptors(h.count)
    | SubstitutionGraphLigature(h, t) => descriptors(h.count)
    | SubstitutionGraphReverse(h, t) => let
            val+ OtReverseLookupAt(info, glyphs, limits, rows) = t
        in
            reverse_all(rows, 1024LL)
        end
    | SubstitutionGraphContext(h, t) => contexts_all(t, 1024LL)
