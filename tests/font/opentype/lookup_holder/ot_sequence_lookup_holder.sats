staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"

(* Test holder of a bound sequence lookup: the lookup of the library is bound to the image it was parsed
   from; the test keeps that image length beside it and compares it once per query. *)
datavtype OtSequenceLookup(kind:int) =
    {m:nat} OtSequenceLookup(kind) of (int(m), OtSequenceLookupOf(kind, m))

datavtype OtSequenceLookupRead(kind:int) =
      SequenceLookupAccepted(kind) of OtSequenceLookup(kind)
    | SequenceLookupRejected(kind) of OtError
