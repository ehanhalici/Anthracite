staload "mem.sats"
staload "data_text/unicode/unicode_property.sats"

(* The compressed property table of dense, the value of every scalar (4 bytes per scalar): the
   bytes a tool writes to disk. *)
fun property_encode{kind:int}{d:nat | 4 * 1114112 <= d}(
    domain: PropertyDomain(kind),
    dense: !BufN(d)
):<1> Buf
