staload "data_font/opentype/tables/opentype_types.sats"

fun ot_packing_of(code: natLte(65535)):<> Option_vt(OtPacking)
(* The words that hold v packed values: ceil(v * width / 16), none for no value. *)
fun ot_packing_words{v:nat | v <= 65536}(
    packing: OtPacking,
    values: int(v)
):<> [w:nat | w <= 32768; v == 0 || w >= 1] int(w)
(* The free low bits of the last word of v packed values: (16 - v * width mod 16) mod 16. *)
fun ot_packing_unused{v:nat | v <= 65536}(
    packing: OtPacking,
    values: int(v)
):<> [u:nat | u <= 15] int(u)
(* Where the value at an index lies: the word holding it, and how many values of the word follow
   it (the first value of a word is the high one). *)
fun ot_packing_slot{i:nat}(
    packing: OtPacking,
    index: int(i)
):<> [k,a:nat | k <= i; a <= 7] @{word = int(k), after = int(a)}
(* The signed field of a word with that many values after it: 2, 4 or 8 bits two's complement. *)
fun ot_packing_field{w:nat | w <= 65535}{a:nat | a <= 7}(
    packing: OtPacking,
    word: int(w),
    after: int(a)
):<> [d:int | ~128 <= d; d <= 127] int(d)
(* 2^exponent for a bit position inside a 16-bit word. *)
fun ot_power2{n:nat | n <= 16}(exponent: int(n)):<> [p:int | 1 <= p; p <= 65536] int(p)
