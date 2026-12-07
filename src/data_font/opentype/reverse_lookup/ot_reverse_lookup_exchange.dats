#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"

implement ot_reverse_slots_exchange{m,n,i}(t, index, slot) = let
    val+ OtReverseSlots(pf, gc | rows, n) = t
in
    array_exch_at<OtReverseSlotOf(m)>(!rows, i2sz(index), slot)
end
