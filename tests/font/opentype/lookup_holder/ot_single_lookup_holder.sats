staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"

(* Test holder of a bound single lookup: the lookup of the library is bound to the image it was parsed from;
   the test keeps that image length beside it and compares it once per query. *)
datavtype OtSingleLookup =
    {m:nat} OtSingleLookup of (int(m), OtSingleLookupOf(m))

datavtype OtSingleLookupRead =
      SingleLookupAccepted of OtSingleLookup
    | SingleLookupRejected of OtError
