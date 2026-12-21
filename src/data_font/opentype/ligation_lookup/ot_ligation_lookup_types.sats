staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"

(* The subtables of a lookup, all bound to the first m bytes of the image. The count is a size
   (n <= SZ_MAX), so the filled prefix always has a successor that fits an int. *)
datavtype OtLigationTables(int,int,int) =
    {m,n,i:nat | i <= n; n <= SZ_MAX}{l:addr} OtLigationTables(m, n, i) of (
        arrayptr(GsubLigatureInfoOf(m), l, n),
        int(n),
        int(i)
    )

datavtype OtLigationTablesRead(m:int) =
      {n:nat | n <= SZ_MAX} LigationTablesAccepted(m) of OtLigationTables(m, n, n)
    | LigationTablesRejected(m) of OtError

datavtype OtLigationLookupOf(m:int) =
    {n,mx:nat | n <= SZ_MAX; mx <= 65535} OtLigationLookupAt(m) of (
        OtLookupInfo(1),
        OtGlyphCount,
        int(mx),
        OtLigationTables(m, n, n)
    )

datavtype OtLigationLookupBoundRead(m:int) =
      LigationLookupBoundAccepted(m) of OtLigationLookupOf(m)
    | LigationLookupBoundRejected(m) of OtError
