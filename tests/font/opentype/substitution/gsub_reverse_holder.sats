staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"

(* Test holder of a bound reverse-chaining subtable: it keeps the image length m beside the subtable of the
   library and compares it once per query with the image it reads. *)
datavtype GsubReverse =
    | {m:nat} GsubReverse of (int(m), GsubReverseOf(m))

datavtype GsubReverseRead =
      ReverseAccepted of GsubReverse
    | ReverseRejected of OtError
