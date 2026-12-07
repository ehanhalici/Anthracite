staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"

(* Test holder of a payload-validated single-substitution subtable: it keeps the image length m beside the
   subtable of the library and compares it once per query with the image it reads. *)
datavtype GsubSingle =
    {m:nat} GsubSingle of (int(m), GsubSingleInfoOf(m))

datavtype GsubSingleRead =
      SingleAccepted of GsubSingle
    | SingleRejected of OtError
