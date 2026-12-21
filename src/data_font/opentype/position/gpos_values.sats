staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"

(* A code the caller does not bound: a byte is a format, anything else is rejected. Only the
   conformance tests call it (they walk codes held as plain ints). *)
fun ot_value_format{c:int}(code: int(c)):<> OtValueFormatRead
(* The same for a uint16 format word a typed reader returned: a byte is a format, a word above 255
   (reserved bits set) is rejected, and the word needs no gate. *)
fun ot_value_format_word{c:nat | c <= 65535}(code: int(c)):<> OtValueFormatRead
(* The format of a code the caller bounded to a byte. *)
fun ot_value_format_of{c:nat | c <= 255}(code: int(c)):<> OtValueFormat
fun ot_adjustment_absent():<> OtAdjustment
(* The device or variation table the offset names, inside the parent after the floor. *)
fun ot_adjustment_parse_n{n,o,l,r,f:nat | o + l <= n; o + l <= SZ_MAX; f <= l}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    offset: int(r),
    floor: int(f)
):<1> OtAdjustmentRead
fun ot_adjustment_sample{p:int}(b: !Buf, value: OtAdjustment, ppem: int(p)):<1> OtPixelSample
(* The glyph positioning callers (outside this module) hold the ppem as a plain int. *)
fun ot_adjustment_sample_n{nb:nat}(
    b: !BufN(nb),
    value: OtAdjustment,
    ppem: natLte(65535)
):<1> OtPixelSample
(* The same for a ppem that carries its index (the face for typed callers). *)
fun ot_adjustment_sample_at{nb:nat}{p:int}(
    b: !BufN(nb),
    value: OtAdjustment,
    ppem: int(p)
):<1> OtPixelSample
(* at is relative to the immediate parent, NOT always the lookup subtable.
   For PairPos format 1 this is the PairSet table. floor covers all its records. *)
fun ot_value_parse{a,f:int}(
    b: !Buf,
    parent: OtSpan,
    at: int(a),
    format: OtValueFormat,
    floor: int(f)
):<1> OtValueRead
(* The same for an offset and a floor inside the parent: the record of the format at the offset
   and the floor after its end are the facts of the caller's types, the parse has no bounds test. *)
fun ot_value_parse_at{n,o,l,a,z,fl:nat | o + l <= n; o + l <= SZ_MAX; a + z <= fl; fl <= l}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    at: int(a),
    format: OtValueFormatOf(z),
    floor: int(fl)
):<1> OtValueRead
fun ot_value_zero():<> OtValueInfo
fun ot_value_sample{p:int}(b: !Buf, value: OtValueInfo, ppem: int(p)):<1> OtValueSample
fun ot_anchor_parse(b: !Buf, span: OtSpan):<1> OtAnchorRead
fun ot_anchor_parse_n{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l)
):<1> OtAnchorRead
(* A contour anchor is returned as a contour descriptor, not falsely resolved
   from the design coordinates: the outline/hinting owner supplies that point. *)
