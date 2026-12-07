staload "mem.sats"

(* The side of an image the loader holds, in pixels: a decoder that reports a size reports at
   most this (the BMP, PNG and JPEG gates admit no more), so width * height * 4 fits a size. *)
stadef IMAGE_SIDE_MAX = 8192

(* A decoder's verdict, built once at the decoder's header gate. The pixels' arm carries the
   accepted size as a static fact: both sides are positive and at most IMAGE_SIDE_MAX; the
   buffer holds width * height * 4 RGBA bytes. The rejection arm carries the empty buffer. The
   caller frees the buffer of either arm. *)
datavtype Decoded =
    | {w,h:pos | w <= IMAGE_SIDE_MAX; h <= IMAGE_SIDE_MAX} DecodedPixels of (int(w), int(h), Buf)
    | DecodedRejected of (Buf)

fun append_rgba_pixel(b: &Buf >> _, r: int, g: int, bl: int, a: int): void
