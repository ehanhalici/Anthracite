#ifndef GSUB_SEQUENCE_FOUND_HATS
#define GSUB_SEQUENCE_FOUND_HATS

staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"

(* A view of some image: the holder binds it to the one it reads. *)
typedef GsubSequenceView = GsubSequenceViewOf(SZ_MAX)

fun gsub_sequence_matched{f:bool}(found: GsubSequenceFoundOf(f)): bool =
    case+ found of
    | SequenceMatched() => true
    | SequenceMissed() => false
    | SequenceOutside() => false

fun gsub_sequence_unmatched(): GsubSequenceViewIn(SZ_MAX, 0) =
    @{found = SequenceMissed(), span = @{offset = 0, length = 0}, count = 0}

#endif
