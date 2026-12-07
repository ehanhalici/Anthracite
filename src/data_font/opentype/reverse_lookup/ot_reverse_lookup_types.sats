staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"

(* A slot of a lookup bound to the first m bytes of the image it was parsed from: the subtable it holds
   is bound to the same image, so a query of it is a proven read with no comparison. The vacant slot is
   the filler of a table array. *)
datavtype OtReverseSlotOf(m:int) =
      ReverseSlotVacantAt(m)
    | {k:nat} ReverseSlotAt(k) of GsubReverseOf(k)

datavtype OtReverseSlotBoundRead(m:int) =
      ReverseSlotBoundAccepted(m) of OtReverseSlotOf(m)
    | ReverseSlotBoundRejected(m) of OtError

(* The subtables of a lookup, all bound to the first m bytes of the image. *)
datavtype OtReverseSlots(int,int) =
    {m,n:nat}{l:addr} OtReverseSlots(m, n) of (
        array_v(OtReverseSlotOf(m), l, n), mfree_gc_v(l) | ptr(l),
        int(n)
    )

datavtype OtReverseSlotsRead(m:int) =
      {n:nat} ReverseSlotsAccepted(m) of OtReverseSlots(m, n)
    | ReverseSlotsRejected(m) of OtError

datavtype OtReverseLookupOf(m:int) =
    {n:nat} OtReverseLookupAt(m) of (OtLookupInfo(1), int, OtContextLimits, OtReverseSlots(m, n))

datavtype OtReverseLookupBoundRead(m:int) =
      ReverseLookupBoundAccepted(m) of OtReverseLookupOf(m)
    | ReverseLookupBoundRejected(m) of OtError

(* The lookup of the box: it holds the image length m it was bound to, compared once per query with the
   image it is read with (a holder that carries m in its type reads with no comparison). *)
datavtype OtReverseLookup =
    {m:nat} OtReverseLookup of (int(m), OtReverseLookupOf(m))

datavtype OtReverseLookupRead =
      ReverseLookupAccepted of OtReverseLookup
    | ReverseLookupRejected of OtError
