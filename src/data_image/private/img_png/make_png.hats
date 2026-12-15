(* A PNG file of one pixel, 69 bytes. *)
implement make_png() = let
    var digits = buf_make(138)
    val () =
        push_hex_row(digits, "89504e470d0a1a0a0000000d4948445200000001000000010802000000907753")
    val () =
        push_hex_row(digits, "de0000000c49444154789c63e0129103000068003d5408a3f70000000049454e")
    val () = push_hex_row(digits, "44ae426082")
in
    hex_file(digits, 80)
end
