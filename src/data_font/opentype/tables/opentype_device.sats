staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

fun ot_device_parse(b: !Buf, span: OtSpan):<1> OtDeviceRead
(* The same over the indexed image: a span proven inside it is parsed with every read proven. *)
fun ot_device_parse_n{n,o,l:nat | o + l <= n}(b: !BufN(n), span: OtSpanAt(o, l)):<1> OtDeviceRead
(* The pixel adjustment for ppem over the indexed image. The stored descriptor is bound to the image once
   per query. *)
fun ot_device_pixels_at{n:nat}{p:int}(
    b: !BufN(n),
    device: OtDeviceInfo,
    ppem: int(p)
):<1> OtDevicePixels
