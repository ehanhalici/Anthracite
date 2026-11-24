staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
(* The signed reading of an unsigned 16-bit word: -32768..32767. *)
fun ot_value_signed16{r:nat | r <= 65535}(raw: int(r)): [s:int | s >= ~32768; s <= 32767] int(s)
fun ot_value_units(b: !Buf,parent: OtSpan,at: int,format: OtValueFormat): OtVector
(* Offset of a device/variation table: 0 when the format has no such field (the NULL offset, i.e.
   absent); ok=false when the word is outside the span, which the value parser rejects (OtBounds). *)
fun ot_value_device_offset(b: !Buf,parent: OtSpan,at: int,field: int): OtWordRead
