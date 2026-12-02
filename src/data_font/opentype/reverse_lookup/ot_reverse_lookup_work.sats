staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"

fun ot_reverse_slot_dispose(slot: OtReverseSlot): void
fun ot_reverse_tables_exchange{n,i:nat | i < n}(
    t: !OtReverseTables(n, n),
    index: int(i),
    slot: &OtReverseSlot >> OtReverseSlot
): void
fun ot_reverse_slot_list_dispose{n:nat}(xs: list_vt(OtReverseSlot, n)): void
fun ot_reverse_tables_make{n:nat}(
    xs: list_vt(OtReverseSlot, n),
    count: int(n)
): OtReverseTables(n, n)
fun ot_reverse_tables_dispose{n,i:nat | i <= n}(tables: OtReverseTables(n, i)): void
fun ot_reverse_slot_parse{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    index: int
): OtReverseSlotRead
fun ot_reverse_slot_limits(slot: !OtReverseSlot): OtContextLimits
(* The bytes a slot's coverage cache is charged with against the work budget: its slot count (a size)
   times the row size, plus a fixed overhead, in size_t (the product of a size and a row size does not
   wrap a 64-bit size_t). *)
fun ot_reverse_slot_cost(slot: !OtReverseSlot): size_t
(* The same as a llint, for the substitution graph's byte total. *)
fun ot_reverse_slot_bytes(slot: !OtReverseSlot): llint
fun ot_reverse_tables_read{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    limits: &OtContextLimits >> OtContextLimits
): OtReverseTablesRead
