staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"

(* Every context program of a lookup is bound to the first m bytes of the image the graph was parsed
   from: a holder that knows m <= the image it reads with queries them with no comparison. *)
datavtype OtPositionContextOf(m:int) =
      PositionContextVacant(m)
    | {k:nat} PositionContext(k) of (OtContextProgramOf(2, k), OtContextLimits)

datavtype OtPositionContexts(int,int,int) =
    {m,n,i:nat | i <= n}{l:addr} OtPositionContexts(m, n, i) of (
        array_v(OtPositionContextOf(m), l, n), mfree_gc_v(l) | ptr(l),
        int(n),
        int(i)
    )

datavtype OtPositionContextRead(m:int) =
      ContextSlotAccepted(m) of OtPositionContextOf(m)
    | ContextSlotRejected(m) of OtError

datavtype OtPositionContextTablesRead(m:int) =
      {n:nat} ContextTablesAccepted(m) of OtPositionContexts(m, n, n)
    | ContextTablesRejected(m) of OtError

(* The entries of a graph are bound to the first m bytes of the image the graph is parsed from: every
   lookup of it is an OtPositionLookupOf(m). Vacant exists only during an exclusive, immediately
   restored native-array loan. *)
datavtype OtPositionGraphEntry(m:int) =
      PositionGraphVacant(m)
    | PositionGraphDirect(m) of OtPositionLookupOf(m)
    | {k,n:nat} PositionGraphContext(k) of (OtLookupInfo(2), OtPositionContexts(k, n, n))

datavtype OtPositionGraphEntryRead(m:int) =
      GraphEntryAccepted(m) of OtPositionGraphEntry(m)
    | GraphEntryRejected(m) of OtError

datavtype OtPositionGraphEntries(int,int,int) =
    {m,n,i:nat | i <= n}{l:addr} OtPositionGraphEntries(m, n, i) of (
        array_v(OtPositionGraphEntry(m), l, n), mfree_gc_v(l) | ptr(l),
        int(n),
        int(i)
    )

(* The graph bound to the first m bytes of its image: a holder that reads with an image of at least m
   bytes needs no comparison below this type. *)
datavtype OtPositionGraphOf(m:int) =
    {n:nat} OtPositionGraphAt(m) of (int, int, OtContextLimits, OtPositionGraphEntries(m, n, n))

(* The graph of the box holds the image length m it was bound to: a holder that reads with another
   image compares it with that image once per graph application. *)
datavtype OtPositionGraph =
    {m:nat} OtPositionGraph of (int(m), OtPositionGraphOf(m))

datavtype OtPositionGraphBoundRead(m:int) =
      PositionGraphBoundAccepted(m) of OtPositionGraphOf(m)
    | PositionGraphBoundRejected(m) of OtError

datavtype OtPositionGraphRead =
      PositionGraphAccepted of OtPositionGraph
    | PositionGraphRejected of OtError
