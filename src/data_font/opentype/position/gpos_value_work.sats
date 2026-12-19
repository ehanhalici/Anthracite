staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"

(* The font units of the fields of the value record of the format at an offset of the parent: the
   record and its fields lie inside the parent, so every read is proven and no field is absent but
   by the format. *)
fun ot_value_units_at{n,o,l,a,z:nat | o + l <= n; o + l <= SZ_MAX; a + z <= l}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    at: int(a),
    format: OtValueFormatOf(z)
):<1> OtVector
(* Offset of a device/variation table: 0 when the format has no such field (the NULL offset, i.e.
   absent). *)
fun ot_value_device_at{n,o,l,a,z:nat | o + l <= n; o + l <= SZ_MAX; a + z <= l}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    at: int(a),
    field: OtFieldOffsetIn(z)
):<1> [v:nat | v <= 65535] int(v)
