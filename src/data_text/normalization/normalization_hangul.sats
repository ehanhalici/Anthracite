staload "data_text/normalization/normalization_types.sats"

typedef HangulParts = @{
    first = int,
    second = int,
    third = int,
    count = int
}

fun normalization_hangul_parts(cp: int): HangulParts
fun normalization_hangul_syllable(cp: int): bool
(* The Hangul syllable composed from left and right; ~1 when the pair does not compose. *)
fun normalization_hangul_compose(left: int, right: int): [r:int | r >= ~1] int(r)
fun normalization_leaf_info(cp: int): NormalizationRow
