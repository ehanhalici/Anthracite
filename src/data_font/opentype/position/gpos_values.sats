staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"

(* A code the caller does not bound: a byte is a format, anything else is rejected. Only the
   conformance tests call it (they walk codes held as plain ints). *)
fun ot_value_format(code: int): OtValueFormatRead
(* The same for a uint16 format word a typed reader returned: a byte is a format, a word above 255
   (reserved bits set) is rejected, and the word needs no gate. *)
fun ot_value_format_word{c:nat | c <= 65535}(code: int(c)): OtValueFormatRead
(* The format of a code the caller bounded to a byte. *)
fun ot_value_format_of{c:nat | c <= 255}(code: int(c)): OtValueFormat
(* Byte offset of the field inside a value record of that format (0..16), or ~1 when the format
   does not include the field. *)
fun ot_value_field{z:int}(format: OtValueFormatOf(z), field: OtValueField): OtFieldOffsetIn(z)
fun ot_adjustment_absent(): OtAdjustment
(* The device or variation table the offset names, inside the parent after the floor. *)
fun ot_adjustment_parse_n{n,o,l,r,f:nat | o + l <= n; o + l <= SZ_MAX; f <= l}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    offset: int(r),
    floor: int(f)
): OtAdjustmentRead
fun ot_adjustment_sample{p:int}(b: !Buf, value: OtAdjustment, ppem: int(p)): OtPixelSample
(* The glyph positioning callers (outside this module) hold the ppem as a plain int. *)
fun ot_adjustment_sample_n{nb:nat}(b: !BufN(nb), value: OtAdjustment, ppem: int): OtPixelSample
(* The same for a ppem that carries its index (the face for typed callers). *)
fun ot_adjustment_sample_at{nb:nat}{p:int}(
    b: !BufN(nb),
    value: OtAdjustment,
    ppem: int(p)
): OtPixelSample
(* at is relative to the immediate parent, NOT always the lookup subtable.
   For PairPos format 1 this is the PairSet table. floor covers all its records. *)
fun ot_value_parse(b: !Buf, parent: OtSpan, at: int, format: OtValueFormat, floor: int): OtValueRead
(* The same for an offset and a floor inside the parent: the record of the format at the offset
   and the floor after its end are the facts of the caller's types, the parse has no bounds test. *)
fun ot_value_parse_at{n,o,l,a,z,fl:nat | o + l <= n; o + l <= SZ_MAX; a + z <= fl; fl <= l}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    at: int(a),
    format: OtValueFormatOf(z),
    floor: int(fl)
): OtValueRead
fun ot_value_zero(): OtValueInfo
fun ot_value_sample{p:int}(b: !Buf, value: OtValueInfo, ppem: int(p)): OtValueSample
fun ot_anchor_parse(b: !Buf, span: OtSpan): OtAnchorRead
fun ot_anchor_parse_n{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l)
): OtAnchorRead
(* A contour anchor is returned as a contour descriptor, not falsely resolved
   from the design coordinates: the outline/hinting owner supplies that point. *)
