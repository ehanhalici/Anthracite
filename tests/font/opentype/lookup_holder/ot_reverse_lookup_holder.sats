staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"

(* Test holder of a bound reverse lookup: the lookup of the library is bound to the image it was parsed
   from; the test keeps that image length beside it and compares it once per pass. *)
datavtype OtReverseLookup =
    {m:nat} OtReverseLookup of (int(m), OtReverseLookupOf(m))

datavtype OtReverseLookupRead =
      ReverseLookupAccepted of OtReverseLookup
    | ReverseLookupRejected of OtError
