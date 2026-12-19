#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_slots.sats"

implement ot_context_slots_make{kind}{m,n}(xs, n) = let
    val (pf, gc | rows) = mem_array_ptr_alloc<OtContextSlotOf(kind,m)>(i2sz(n))
    val () = array_initize_list_vt<OtContextSlotOf(kind,m)>(!rows, n, xs)
in
    OtContextSlots(pf, gc | rows, n, n)
end

implement ot_context_slot_dispose(slot) =
    case+ slot of
    | ~ContextSlotVacant() => ()
    | ~ContextSlot(program, limits) => ot_context_dispose_of(program)

implement ot_context_slot_list_dispose{kind}{m,n}(xs) = dispose(xs) where
{
    fun dispose{k:nat} .<k>. (xs: list_vt(OtContextSlotOf(kind, m), k)):<1> void =
        case+ xs of
        | ~list_vt_nil() => ()
        | ~list_vt_cons(x, tail) => let
                val () = ot_context_slot_dispose(x)
            in
                dispose(tail)
            end
}

implement (kind: int, m: int) array_uninitize$clear<OtContextSlotOf(kind,m)>(i, x) = let
    val owned = x
in
    ot_context_slot_dispose(owned)
end

implement ot_context_slots_dispose{kind}{m,n,i}(t) = let
    val+ ~OtContextSlots(pf, gc | rows, n, i) = t
    val () = array_uninitize<OtContextSlotOf(kind,m)>(!rows, i2sz(n))
in
    mem_array_ptr_free<OtContextSlotOf(kind,m)>(pf, gc | rows, i2sz(n))
end
