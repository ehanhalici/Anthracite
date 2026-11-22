staload "data_font/opentype/tables/opentype_types.sats"
fun ot_packing_of(code: int): Option_vt(OtPacking)
fun ot_packing_bits(packing: OtPacking): int
fun ot_packing_base(packing: OtPacking): int
(* 2^exponent for a bit position inside a 16-bit word; ot_mod16 reduces an arithmetic
   position to that range with the bound in its type. *)
fun ot_mod16(a: int): [r:nat | r < 16] int(r)
fun ot_power2 {n:nat | n <= 16} (exponent: int(n)): int
