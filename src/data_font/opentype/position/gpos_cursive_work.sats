staload "mem.sats"

(* One Offset16 field location per entry and exit anchor of k covered glyphs (a uint16 count). *)
fun gpos_cursive_fields{n:nat | n <= 65535}(count: int(n)):<1> Buf
