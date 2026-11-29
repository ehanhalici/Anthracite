staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"

fun ot_value_format(code: int): OtValueFormatRead
(* Byte offset of the field inside a value record of that format (0..16), or ~1 when the format
   does not include the field. *)
fun ot_value_field(format: OtValueFormat, field: OtValueField): OtFieldOffset
fun ot_adjustment_absent(): OtAdjustment
fun ot_adjustment_parse_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    offset: int,
    floor: int
): OtAdjustmentRead
fun ot_adjustment_sample(b: !Buf, value: OtAdjustment, ppem: int): OtPixelSample
fun ot_adjustment_sample_n{nb:nat}(b: !BufN(nb), value: OtAdjustment, ppem: int): OtPixelSample
(* at is relative to the immediate parent, NOT always the lookup subtable.
   For PairPos format 1 this is the PairSet table. floor covers all its records. *)
fun ot_value_parse(b: !Buf, parent: OtSpan, at: int, format: OtValueFormat, floor: int): OtValueRead
fun ot_value_parse_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    at: int,
    format: OtValueFormat,
    floor: int
): OtValueRead
fun ot_value_zero(): OtValueInfo
fun ot_value_sample(b: !Buf, value: OtValueInfo, ppem: int): OtValueSample
fun ot_anchor_parse(b: !Buf, span: OtSpan): OtAnchorRead
fun ot_anchor_parse_n{n,o,l:nat | o + l <= n}(b: !BufN(n), span: OtSpanAt(o, l)): OtAnchorRead
(* A contour anchor is returned as a contour descriptor, not falsely resolved
   from the design coordinates: the outline/hinting owner supplies that point. *)
