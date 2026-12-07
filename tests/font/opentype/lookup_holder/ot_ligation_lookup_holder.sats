staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"

(* Test holder of a bound ligation lookup: the lookup of the library is bound to the image it was parsed
   from; the test keeps that image length beside it and compares it once per query. *)
datavtype OtLigationLookup =
    {m:nat} OtLigationLookup of (int(m), OtLigationLookupOf(m))

datavtype OtLigationLookupRead =
      LigationLookupAccepted of OtLigationLookup
    | LigationLookupRejected of OtError
