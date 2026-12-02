staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"

datatype OtSingleEnvelope =
      SingleDirect
    | SingleExtended

typedef OtSingleHeader = @{
    span = OtSpan,
    envelope = OtSingleEnvelope,
    flags = OtLookupFlags,
    count = natLte(65535),
    floor = int,
    markSet = natLte(65535)
}

datavtype OtSingleHeaderRead =
      SingleHeaderAccepted of OtSingleHeader
    | SingleHeaderRejected of OtError

(* The subtables of a lookup, all bound to the first m bytes of the image. The count is a size
   (n <= SZ_MAX), so the filled prefix always has a successor that fits an int. *)
datavtype OtSingleTables(int,int,int) =
    {m,n:nat | n <= SZ_MAX}{i:nat | i <= n}{l:addr} OtSingleTables(m, n, i) of (
        arrayptr(GsubSingleInfoOf(m), l, n),
        int(n),
        int(i)
    )

datavtype OtSingleTablesRead(m:int) =
      {n:nat | n <= SZ_MAX} SingleTablesAccepted(m) of OtSingleTables(m, n, n)
    | SingleTablesRejected(m) of OtError

datavtype OtSingleLookupOf(m:int) =
    {n,g:nat | n <= SZ_MAX} OtSingleLookupAt(m) of (OtSingleHeader, int(g), OtSingleTables(m, n, n))

datavtype OtSingleLookupBoundRead(m:int) =
      SingleLookupBoundAccepted(m) of OtSingleLookupOf(m)
    | SingleLookupBoundRejected(m) of OtError

(* The lookup of the box: it holds the image length m it was bound to, compared once per query with the
   image it is read with (a holder that carries m in its type reads with no comparison). *)
datavtype OtSingleLookup =
    {m:nat} OtSingleLookup of (int(m), OtSingleLookupOf(m))

datavtype OtSingleLookupRead =
      SingleLookupAccepted of OtSingleLookup
    | SingleLookupRejected of OtError
