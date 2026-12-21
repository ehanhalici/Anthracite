(* Is the byte at i, inside the range [0, e) of the text, the byte ch / a space or tab? Shared by
   the block and the inline parser; needs foundation/ascii_scan.hats for is_space_tab. *)
fun is_byte_in{n,t:nat}{i,e:nat | e <= t}(
    d: !DocOf(n, t),
    i: int(i),
    e: int(e),
    ch: DocByte
):<1> bool = if i < e then doc_byte_at(d, i) = ch else false

fun is_space_tab_in{n,t:nat}{i,e:nat | e <= t}(d: !DocOf(n, t), i: int(i), e: int(e)):<1> bool =
    if i < e then
        is_space_tab(doc_byte_at(d, i))
    else
        false
