staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"

(* The glyph-domain size of a font, gated once where the graph is parsed. *)
typedef OtGlyphCount = [g:pos | g <= 65535] int(g)

(* Every context program of a lookup is bound to the first m bytes of the image the graph was parsed
   from: a holder that knows m <= the image it reads with queries them with no comparison. *)
datavtype OtSubstitutionContextOf(m:int) =
      SubstitutionContextVacant(m)
    | {k:nat} SubstitutionContext(k) of (OtContextProgramOf(1, k), OtContextLimits)

datavtype OtSubstitutionContexts(int,int,int) =
    {m,n,i:nat | i <= n}{l:addr} OtSubstitutionContexts(m, n, i) of (
        array_v(OtSubstitutionContextOf(m), l, n), mfree_gc_v(l) | ptr(l),
        int(n),
        int(i)
    )

datavtype OtSubstitutionContextRead(m:int) =
      SubContextSlotAccepted(m) of OtSubstitutionContextOf(m)
    | SubContextSlotRejected(m) of OtError

datavtype OtSubstitutionContextTablesRead(m:int) =
      {n:nat} SubContextTablesAccepted(m) of OtSubstitutionContexts(m, n, n)
    | SubContextTablesRejected(m) of OtError

(* An entry of a graph bound to the first m bytes of the image it was parsed from (the lookups it
   holds are bound to the same image). The vacant entry is the filler of an array exchange. *)
datavtype OtSubstitutionGraphEntryOf(m:int) =
      SubstitutionGraphVacant(m)
    | {k:nat} SubstitutionGraphSingle(k) of (OtLookupInfo(1), OtSingleLookupOf(k))
    | {k:nat} SubstitutionGraphMultiple(k) of (OtLookupInfo(1), OtSequenceLookupOf(2, k))
    | {k:nat} SubstitutionGraphAlternate(k) of (OtLookupInfo(1), OtSequenceLookupOf(3, k))
    | {k:nat} SubstitutionGraphLigature(k) of (OtLookupInfo(1), OtLigationLookupOf(k))
    | {k:nat} SubstitutionGraphReverse(k) of (OtLookupInfo(1), OtReverseLookupOf(k))
    | {k,n:nat} SubstitutionGraphContext(k) of (OtLookupInfo(1), OtSubstitutionContexts(k, n, n))

datavtype OtSubstitutionGraphEntryRead(m:int) =
      SubGraphEntryAccepted(m) of OtSubstitutionGraphEntryOf(m)
    | SubGraphEntryRejected(m) of OtError

datavtype OtSubstitutionGraphEntries(int,int,int) =
    {m,n,i:nat | i <= n}{l:addr} OtSubstitutionGraphEntries(m, n, i) of (
        array_v(OtSubstitutionGraphEntryOf(m), l, n), mfree_gc_v(l) | ptr(l),
        int(n),
        int(i)
    )

(* The graph bound to the first m bytes of its image, with no length of its own: a holder that carries m
   once (the native shape cache) compares it once per shaping call, after which every lookup and context
   program of the graph is a proven read. *)
datavtype OtSubstitutionGraphOf(m:int) =
    {n:nat} OtSubstitutionGraphAt(m) of (
        int,
        int,
        OtContextLimits,
        OtSubstitutionGraphEntries(m, n, n)
    )

datavtype OtSubstitutionGraphBoundRead(m:int) =
      SubstitutionGraphBoundAccepted(m) of OtSubstitutionGraphOf(m)
    | SubstitutionGraphBoundRejected(m) of OtError

(* The graph holds the image length m it was bound to (every lookup and context program in it is bound
   to the first m bytes of that image): a graph application compares m with the image it reads with
   once, then every query in it reads with no comparison. *)
datavtype OtSubstitutionGraph =
    {m,n:nat} OtSubstitutionGraph of (
        int(m),
        int,
        int,
        OtContextLimits,
        OtSubstitutionGraphEntries(m, n, n)
    )

datavtype OtSubstitutionGraphRead =
      SubstitutionGraphAccepted of OtSubstitutionGraph
    | SubstitutionGraphRejected of OtError
