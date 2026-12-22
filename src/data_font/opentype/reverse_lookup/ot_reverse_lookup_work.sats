staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/mem_bytes.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"

fun ot_reverse_slot_of_dispose{m:int}(slot: OtReverseSlotOf(m)):<1> void
fun ot_reverse_slot_of_list_dispose{m,n:nat}(xs: list_vt(OtReverseSlotOf(m), n)):<1> void
fun ot_reverse_slots_make{m,n:nat | n <= SZ_MAX}(
    xs: list_vt(OtReverseSlotOf(m), n),
    count: int(n)
):<1> OtReverseSlots(m, n)
fun ot_reverse_slots_dispose{m,n:nat}(slots: OtReverseSlots(m, n)):<1> void
fun ot_reverse_slots_exchange{m,n,i:nat | i < n}(
    t: !OtReverseSlots(m, n),
    index: int(i),
    slot: &OtReverseSlotOf(m) >> OtReverseSlotOf(m)
):<!wrt> void
fun ot_reverse_slot_parse_bound{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    index: natLte(65535)
):<1> OtReverseSlotBoundRead(nb)
fun ot_reverse_slot_of_limits{m:nat}(slot: !OtReverseSlotOf(m)):<> OtContextLimits

(* What a slot's coverage cache is charged against the work budget, in bytes: one coverage row costs
   OT_COVERAGE_ROW_BYTES (the size of the flat row descriptor, a unit of the charge) and the cache a
   fixed overhead. The charge is taken from the budget that is left, never formed on its own: the slot
   count (a size) times the row size does not fit an int. The result is the budget left after the
   charge, or ~1 when the charge exceeds it (the vacant slot is charged nothing). *)
stadef OT_COVERAGE_ROW_BYTES = 24
stadef OT_SLOT_OVERHEAD = 1024

fun ot_reverse_slot_of_charge{m:nat}{r:nat | r <= OT_WORK_MAX}(
    slot: !OtReverseSlotOf(m),
    remaining: int(r)
):<> [q:int | q == ~1 || (0 <= q && q <= r)] int(q)
(* The same as a byte count, for the substitution graph's byte total. *)
fun ot_reverse_slot_of_bytes{m:nat}(slot: !OtReverseSlotOf(m)):<> MemBytes
fun ot_reverse_slots_read{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    limits: &OtContextLimits >> OtContextLimits
):<1> OtReverseSlotsRead(nb)
