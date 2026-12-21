staload "mem.sats"
staload "data_image/img_common.sats"

(* The verdict of the header gate: the accepted size as a static fact and the pixels, or the
   rejection's reason and the empty buffer (nothing is logged here). The caller frees the buffer. *)
fun decode_png_sized(src: !Buf):<1> Decoded
fun make_png():<1> Buf
