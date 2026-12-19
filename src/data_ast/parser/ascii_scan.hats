(* Is the byte at i, inside the range [0, e), the byte ch / a space or tab? Shared by the block
   and the inline parser; needs foundation/ascii_scan.hats for is_space_tab. *)
fun is_byte_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int, ch: int):<1> bool =
    case+ doc_byte_in(d, i, e) of
    | @{found = true, at = b} => ieq(b, ch)
    | @{found = false, at = _} => false

fun is_space_tab_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int):<1> bool =
    case+ doc_byte_in(d, i, e) of
    | @{found = true, at = b} => is_space_tab(b)
    | @{found = false, at = _} => false
