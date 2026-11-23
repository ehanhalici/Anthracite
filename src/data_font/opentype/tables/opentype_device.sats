staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
fun ot_device_parse(b: !Buf,span: OtSpan): OtDeviceRead
(* The pixel adjustment for ppem, 0 outside the table's size range. Each entry is a 2, 4 or 8 bit signed
   field, so it lies in -128..127 (a value read outside that is logged and held at the end). *)
fun ot_device_pixels(b: !Buf,device: OtDeviceInfo,ppem: int): [d:int | d >= ~128; d <= 127] int(d)
