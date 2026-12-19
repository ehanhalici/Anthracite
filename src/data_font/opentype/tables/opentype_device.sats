staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

fun ot_device_parse(b: !Buf, span: OtSpan):<1> OtDeviceRead
(* The same over the indexed image: a span proven inside it is parsed with every read proven. *)
fun ot_device_parse_n{n,o,l:nat | o + l <= n}(b: !BufN(n), span: OtSpanAt(o, l)):<1> OtDeviceRead
(* The pixel adjustment for ppem, 0 outside the table's size range. Each entry is a 2, 4 or 8 bit signed
   field, so it lies in -128..127 (a value read outside that is logged and held at the end). *)
fun ot_device_pixels(
    b: !Buf,
    device: OtDeviceInfo,
    ppem: int
):<1> [d:int | d >= ~128; d <= 127] int(d)
(* The same over the indexed image: the stored descriptor is bound to it once per query. *)
fun ot_device_pixels_n{n:nat}(
    b: !BufN(n),
    device: OtDeviceInfo,
    ppem: int
):<1> [d:int | d >= ~128; d <= 127] int(d)
(* The same for a ppem that carries its index (the face for typed callers); the plain faces lift
   theirs at the entry. *)
fun ot_device_pixels_at{n:nat}{p:int}(
    b: !BufN(n),
    device: OtDeviceInfo,
    ppem: int(p)
):<1> [d:int | d >= ~128; d <= 127] int(d)
