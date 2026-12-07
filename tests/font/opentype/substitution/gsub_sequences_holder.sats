staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"

(* Test holder of a sequence-set subtable: the subtable of the library is bound to the first m bytes of its
   image (it carries m in its info); the test compares it once per query with the image it reads. *)
datavtype GsubSequences(kind:int) =
    {m:nat} GsubSequences(kind) of GsubSequenceInfoOf(m)

datavtype GsubSequencesRead(kind:int) =
    | SequencesAccepted(kind) of GsubSequences(kind)
    | SequencesRejected(kind) of OtError
