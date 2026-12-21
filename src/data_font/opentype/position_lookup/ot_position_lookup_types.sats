staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"

(* The payloads of a lookup, all bound to the first m bytes of the image the lookup is parsed from.
   Vacant exists only during an exclusive, immediately restored native-array loan. No public query
   accepts a partially ingested table owner. *)
datavtype OtPositionPayloadOf(m:int) =
      PositionPayloadVacant(m)
    | PositionPayloadSingle(m) of GposSingleOf(m)
    | PositionPayloadPair(m) of GposPairsOf(m)
    | PositionPayloadCursive(m) of GposCursiveOf(m)
    | PositionPayloadBase(m) of GposMarkMatrixOf(4, m)
    | PositionPayloadLigature(m) of GposMarkLigatureOf(m)
    | PositionPayloadMark(m) of GposMarkMatrixOf(6, m)

datavtype OtPositionPayloadRead(m:int) =
      PositionPayloadAccepted(m) of OtPositionPayloadOf(m)
    | PositionPayloadRejected(m) of OtError

datavtype OtPositionTables(int,int,int) =
    {m,n,i:nat | i <= n}{l:addr} OtPositionTables(m, n, i) of (
        array_v(OtPositionPayloadOf(m), l, n), mfree_gc_v(l) | ptr(l),
        int(n),
        int(i)
    )

datavtype OtPositionTablesRead(m:int) =
      {n:nat} PositionTablesAccepted(m) of OtPositionTables(m, n, n)
    | PositionTablesRejected(m) of OtError

datavtype OtPositionLookupOf(m:int) =
    {n:nat} OtPositionLookupAt(m) of (
        OtLookupInfo(2),
        OtLookupKind(2),
        OtGlyphCount,
        OtPositionTables(m, n, n)
    )

datavtype OtPositionLookupBoundRead(m:int) =
      PositionLookupBoundAccepted(m) of OtPositionLookupOf(m)
    | PositionLookupBoundRejected(m) of OtError

(* The lookup of the box holds the image length m it was bound to: a holder that reads with another
   image compares it with that image once per lookup query. *)
datavtype OtPositionLookup =
    {m:nat} OtPositionLookup of (int(m), OtPositionLookupOf(m))

datavtype OtPositionLookupRead =
      PositionLookupAccepted of OtPositionLookup
    | PositionLookupRejected of OtError
