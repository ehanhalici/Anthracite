staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"

fun ot_reverse_slot_of_dispose{m:int}(slot: OtReverseSlotOf(m)): void
fun ot_reverse_slot_of_list_dispose{m,n:nat}(xs: list_vt(OtReverseSlotOf(m), n)): void
fun ot_reverse_slots_make{m,n:nat}(
    xs: list_vt(OtReverseSlotOf(m), n),
    count: int(n)
): OtReverseSlots(m, n)
fun ot_reverse_slots_dispose{m,n:nat}(slots: OtReverseSlots(m, n)): void
fun ot_reverse_slots_exchange{m,n,i:nat | i < n}(
    t: !OtReverseSlots(m, n),
    index: int(i),
    slot: &OtReverseSlotOf(m) >> OtReverseSlotOf(m)
): void
fun ot_reverse_slot_parse_bound{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    index: int
): OtReverseSlotBoundRead(nb)
fun ot_reverse_slot_of_limits{m:nat}(slot: !OtReverseSlotOf(m)): OtContextLimits
(* The bytes a slot's coverage cache is charged with against the work budget: its slot count (a size)
   times the row size, plus a fixed overhead, in size_t (the product of a size and a row size does not
   wrap a 64-bit size_t). *)
fun ot_reverse_slot_of_cost{m:nat}(slot: !OtReverseSlotOf(m)): size_t
(* The same as a llint, for the substitution graph's byte total. *)
fun ot_reverse_slot_of_bytes{m:nat}(slot: !OtReverseSlotOf(m)): llint
fun ot_reverse_slots_read{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    limits: &OtContextLimits >> OtContextLimits
): OtReverseSlotsRead(nb)
