staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"

(* Test holder of a ligature-set subtable: the subtable of the library is bound to the first m bytes of its
   image (it carries m in its info); the test compares it once per query with the image it reads. *)
datavtype GsubLigatures =
    {m:nat} GsubLigatures of GsubLigatureInfoOf(m)

datavtype GsubLigaturesRead =
      LigaturesAccepted of GsubLigatures
    | LigaturesRejected of OtError
