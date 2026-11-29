staload "mem.sats"
staload "data_text/unicode/unicode_property.sats"

(* The compressed property table of dense (the bytes a tool writes to disk), or None_vt when
   dense does not hold every scalar. *)
fun property_encode{kind:int}(domain: PropertyDomain(kind), dense: &Buf): Option_vt(Buf)
