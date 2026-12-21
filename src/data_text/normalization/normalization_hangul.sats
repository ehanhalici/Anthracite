staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"

(* The jamo of a Hangul syllable: count is 2 (first, second) or 3, or 0 for any other scalar. *)
typedef HangulCount = [c:nat | c <= 3] int(c)

typedef HangulParts = @{
    first = UnicodeScalar,
    second = UnicodeScalar,
    third = UnicodeScalar,
    count = HangulCount
}

fun normalization_hangul_parts_of(cp: UnicodeScalar):<> HangulParts
(* The Hangul syllable composed from left and right; ~1 when the pair does not compose. *)
fun normalization_hangul_compose_of(left: UnicodeScalar, right: UnicodeScalar):<> UnicodeScalarRead
(* The row of a scalar the table does not list: a leaf (length 1), or a Hangul syllable of two or three
   jamo. It has no mapping words, so its empty span lies inside a table of any m of them. *)
fun normalization_leaf_info_of{m:nat}(cp: UnicodeScalar):<> NormalizationRowOf(m)
fun normalization_hangul_syllable(cp: UnicodeScalar):<> bool
