staload "data_font/opentype/tables/opentype_types.sats"
fun ot_packing_of(code: int): Option_vt(OtPacking)
(* The field width in bits: 2, 4 or 8. *)
fun ot_packing_bits(packing: OtPacking): [b:nat | b <= 8] int(b)
(* 2 to the width: 4, 16 or 256. *)
fun ot_packing_base(packing: OtPacking): [b:nat | b <= 256] int(b)
(* 2^exponent for a bit position inside a 16-bit word; ot_mod16 reduces an arithmetic
   position to that range with the bound in its type. *)
fun ot_mod16(a: int): [r:nat | r < 16] int(r)
fun ot_power2 {n:nat | n <= 16} (exponent: int(n)): int
