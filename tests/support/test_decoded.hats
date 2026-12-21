(* The size faces of the image decoders for the tests: the pixels with their size, or 0 x 0 and
   the empty buffer for a rejection. The caller frees the buffer. *)
#ifndef TEST_DECODED_HATS
#define TEST_DECODED_HATS

staload "mem.sats"
staload "data_image/img_common.sats"
staload "data_image/img_bmp.sats"
staload "data_image/img_png.sats"
staload "data_image/img_jpg.sats"

fun decoded_sizes(dec: Decoded, wout: &int >> _, hout: &int >> _): Buf =
    case+ dec of
    | ~DecodedPixels(w, h, px) => let
            val () = wout := w
            val () = hout := h
        in
            px
        end
    | ~DecodedRejected(px) => let
            val () = wout := 0
            val () = hout := 0
        in
            px
        end
    | ~DecodedRejectedFor(_, px) => let
            val () = wout := 0
            val () = hout := 0
        in
            px
        end

fun decode_bmp(src: !Buf, wout: &int >> _, hout: &int >> _): Buf =
    decoded_sizes(decode_bmp_sized(src), wout, hout)

fun decode_png(src: !Buf, wout: &int >> _, hout: &int >> _): Buf =
    decoded_sizes(decode_png_sized(src), wout, hout)

fun decode_jpg(src: !Buf, wout: &int >> _, hout: &int >> _): Buf =
    decoded_sizes(decode_jpg_sized(src), wout, hout)

#endif
