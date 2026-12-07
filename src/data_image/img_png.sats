staload "mem.sats"
staload "data_image/img_common.sats"

(* The verdict of the header gate: the accepted size as a static fact and the pixels, or the empty
   rejection buffer (logged). The caller frees the buffer. *)
fun decode_png_sized(src: !Buf): Decoded
fun decode_png(src: !Buf, wout: &int >> _, hout: &int >> _): Buf
fun make_png(): Buf
