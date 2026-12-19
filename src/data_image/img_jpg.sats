staload "mem.sats"
staload "data_image/img_common.sats"

(* Success: positive dimensions and width * height * 4 RGBA bytes in buf_len.
   Failure: both dimensions and buf_len are zero; the caller still frees Buf.
   Supported: 8-bit Huffman SOF0/SOF1/SOF2, up to 8192 pixels per dimension.
   No production C JPEG fallback is called.
   The verdict of the frame gate: the accepted size (1..8192 per side) as a static fact and the
   pixels, or the empty rejection buffer. The caller frees the buffer. *)
fun decode_jpg_sized(src: !Buf):<1> Decoded
fun decode_jpg(src: !Buf, wout: &int >> _, hout: &int >> _):<1> Buf
fun make_jpg():<1> Buf
