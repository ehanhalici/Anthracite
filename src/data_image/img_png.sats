staload "mem.sats"
staload "data_image/img_common.sats"

(* The verdict of the header gate: the accepted size as a static fact and the pixels, or the
   rejection's reason and the empty buffer (nothing is logged here). The caller frees the buffer. *)
fun decode_png_sized(src: !Buf):<1> Decoded
(* The verdict as decoded_sizes gives it (a rejection's line written). *)
fun decode_png(src: !Buf, wout: &int >> _, hout: &int >> _):<1> Buf
fun make_png():<1> Buf
