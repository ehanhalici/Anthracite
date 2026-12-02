staload "data_text/normalization/normalization_types.sats"

typedef HangulParts = @{
    first = int,
    second = int,
    third = int,
    count = [c:nat | c <= 3] int(c)
}

(* The typed faces: the scalar carries its index, so the Hangul arithmetic is proven
   (foundation/arith_strict.hats) and needs no lift. *)
fun normalization_hangul_parts_of{v:int}(cp: int(v)):<> HangulParts
(* The Hangul syllable composed from left and right; ~1 when the pair does not compose. *)
fun normalization_hangul_compose_of{l,r:int}(
    left: int(l),
    right: int(r)
):<> [c:int | c >= ~1] int(c)
fun normalization_leaf_info_of{v:int}(cp: int(v)):<> NormalizationRow

(* The plain-int faces for callers whose scalar is not yet indexed: each lifts its
   argument once through the module's scalar gate and calls the typed face. *)
fun normalization_hangul_parts(cp: int): HangulParts
fun normalization_hangul_syllable(cp: int):<> bool
fun normalization_hangul_compose(left: int, right: int): [r:int | r >= ~1] int(r)
fun normalization_leaf_info(cp: int): NormalizationRow
