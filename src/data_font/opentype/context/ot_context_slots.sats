staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"

(* Every context program of a lookup is bound to the first m bytes of the image the graph was parsed
   from: a holder that knows m <= the image it reads with queries them with no comparison. The kind is
   the layout table (1 = GSUB, 2 = GPOS) the program belongs to. *)
datavtype OtContextSlotOf(kind:int,m:int) =
      ContextSlotVacant(kind, m)
    | {k:nat} ContextSlot(kind, k) of (OtContextProgramOf(kind, k), OtContextLimits)

datavtype OtContextSlots(int,int,int,int) =
    {kind:int}{m,n,i:nat | i <= n}{l:addr} OtContextSlots(kind, m, n, i) of (
        array_v(OtContextSlotOf(kind, m), l, n), mfree_gc_v(l) | ptr(l),
        int(n),
        int(i)
    )

datavtype OtContextSlotRead(kind:int,m:int) =
      ContextSlotAccepted(kind, m) of OtContextSlotOf(kind, m)
    | ContextSlotRejected(kind, m) of OtError

datavtype OtContextTablesRead(kind:int,m:int) =
      {n:nat} ContextTablesAccepted(kind, m) of OtContextSlots(kind, m, n, n)
    | ContextTablesRejected(kind, m) of OtError

fun ot_context_slot_dispose{kind:int}{m:int}(slot: OtContextSlotOf(kind, m)):<1> void
fun ot_context_slot_list_dispose{kind:int}{m,n:nat}(
    xs: list_vt(OtContextSlotOf(kind, m), n)
):<1> void
fun ot_context_slots_make{kind:int}{m,n:nat | n <= SZ_MAX}(
    xs: list_vt(OtContextSlotOf(kind, m), n),
    n: int(n)
):<1> OtContextSlots(kind, m, n, n)
fun ot_context_slots_dispose{kind:int}{m,n,i:nat | i <= n}(
    t: OtContextSlots(kind, m, n, i)
):<1> void
