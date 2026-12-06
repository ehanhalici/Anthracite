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
(* The row of a scalar the table does not list: a leaf (length 1), or a Hangul syllable of two or three jamo. *)
fun normalization_leaf_info_of{v:int}(cp: int(v)):<> NormalizationRow

(* True iff the plain scalar is a Hangul syllable (a comparison; nothing is indexed). *)
fun normalization_hangul_syllable(cp: int):<> bool
