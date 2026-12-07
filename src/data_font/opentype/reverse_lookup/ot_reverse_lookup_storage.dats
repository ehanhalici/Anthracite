#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"
staload "mem.sats"
#include "mem_array.hats"

implement ot_reverse_slots_make{m,n}(xs, n) = let
    val (pf, gc | rows) = mem_array_ptr_alloc<OtReverseSlotOf(m)>(i2sz(n))
    val () = array_initize_list_vt<OtReverseSlotOf(m)>(!rows, n, xs)
in
    OtReverseSlots(pf, gc | rows, n)
end

implement ot_reverse_slot_of_dispose(slot) =
    case+ slot of
    | ~ReverseSlotVacantAt() => ()
    | ~ReverseSlotAt(t) => gsub_reverse_dispose_of(t)

implement ot_reverse_slot_of_list_dispose{m,n}(xs) = dispose(xs) where
{
    fun dispose{k:nat} .<k>. (xs: list_vt(OtReverseSlotOf(m), k)): void =
        case+ xs of
        | ~list_vt_nil() => ()
        | ~list_vt_cons(x, tail) => let
                val () = ot_reverse_slot_of_dispose(x)
            in
                dispose(tail)
            end
}

implement (m: int) array_uninitize$clear<OtReverseSlotOf(m)>(i, x) = let
    val owned = x
in
    ot_reverse_slot_of_dispose(owned)
end

implement ot_reverse_slots_dispose{m,n}(t) = let
    val+ ~OtReverseSlots(pf, gc | rows, n) = t
    val () = array_uninitize<OtReverseSlotOf(m)>(!rows, i2sz(n))
in
    mem_array_ptr_free<OtReverseSlotOf(m)>(pf, gc | rows, i2sz(n))
end

implement ot_reverse_lookup_dispose_of(t) = let
    val+ ~OtReverseLookupAt(h, glyphs, limits, slots) = t
in
    ot_reverse_slots_dispose(slots)
end

implement ot_reverse_lookup_dispose(t) = let
    val+ ~OtReverseLookup(m, inner) = t
in
    ot_reverse_lookup_dispose_of(inner)
end
