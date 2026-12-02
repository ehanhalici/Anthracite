staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"

(* The subtables of a lookup, all bound to the first m bytes of the image. The count is a size
   (n <= SZ_MAX), so the filled prefix always has a successor that fits an int. *)
datavtype OtSequenceTables(int,int,int) =
    {m,n:nat | n <= SZ_MAX}{i:nat | i <= n}{l:addr} OtSequenceTables(m, n, i) of (
        arrayptr(GsubSequenceInfoOf(m), l, n),
        int(n),
        int(i)
    )

datavtype OtSequenceTablesRead(m:int) =
      {n:nat | n <= SZ_MAX} SequenceTablesAccepted(m) of OtSequenceTables(m, n, n)
    | SequenceTablesRejected(m) of OtError

datavtype OtSequenceLookupOf(kind:int,m:int) =
    {n,g:nat | n <= SZ_MAX} OtSequenceLookupAt(kind, m) of (
        OtLookupInfo(1),
        int(g),
        OtSequenceTables(m, n, n)
    )

datavtype OtSequenceLookupBoundRead(kind:int,m:int) =
      SequenceLookupBoundAccepted(kind, m) of OtSequenceLookupOf(kind, m)
    | SequenceLookupBoundRejected(kind, m) of OtError

(* The lookup of the box: it holds the image length m it was bound to, compared once per query with the
   image it is read with. *)
datavtype OtSequenceLookup(kind:int) =
    {m:nat} OtSequenceLookup(kind) of (int(m), OtSequenceLookupOf(kind, m))

datavtype OtSequenceLookupRead(kind:int) =
      SequenceLookupAccepted(kind) of OtSequenceLookup(kind)
    | SequenceLookupRejected(kind) of OtError
