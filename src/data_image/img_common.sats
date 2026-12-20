staload "mem.sats"
staload "foundation/arith.sats"

(* The side of an image the loader holds, in pixels: a decoder that reports a size reports at
   most this (the BMP, PNG and JPEG gates admit no more), so width * height * 4 fits a size. *)
stadef IMAGE_SIDE_MAX = 8192

(* A row of the product h * w that starts at rb = y * w, with y < h, ends within it (the resize
   rows and the BMP pixel rows). *)
prfun row_fit{h,w,a,y,rb:int | 0 <= y; y < h; 0 <= w}(
    pf: MUL(h, w, a),
    pfy: MUL(y, w, rb)
): [rb + w <= a] void

(* The reason a rejection is logged with (decode_reject_line): a BMP header field or a PNG stream.
   A JPEG and an unknown format are rejected without a line. *)
datatype RejectLine =
    | LineBmpHeader
    | LinePngStream

(* A decoder's verdict, built once at the decoder's header gate. The pixels' arm carries the
   accepted size as a static fact: both sides are positive and at most IMAGE_SIDE_MAX; the
   buffer holds width * height * 4 RGBA bytes. The rejection arms carry the empty buffer, one of
   them with the reason it is logged with. The caller frees the buffer of every arm. *)
datavtype Decoded =
    | {w,h:pos | w <= IMAGE_SIDE_MAX; h <= IMAGE_SIDE_MAX} DecodedPixels of (int(w), int(h), Buf)
    | DecodedRejected of (Buf)
    | DecodedRejectedFor of (RejectLine, Buf)

(* The text of a rejection's line. *)
fun decode_reject_line(r: RejectLine):<> string
(* The size faces of a verdict: the pixels with their size, or 0 x 0 and the empty buffer for a
   rejection (its line is the shell's, from decode_reject_line). The caller frees the buffer. *)
fun decoded_sizes(dec: Decoded, wout: &int >> _, hout: &int >> _):<1> Buf

(* A file written as hex digits, two per byte, in rows of at most 32 bytes: push_hex_row gathers the
   rows, hex_file releases them and gives the bytes in a buffer of the given capacity. *)
fun push_hex_row(digits: &Buf >> _, row: string):<1> void
fun hex_file{c:nat | c <= SZ_MAX}(digits: Buf, capacity: int(c)):<1> Buf
fun append_rgba_pixel(b: &Buf >> _, r: int, g: int, bl: int, a: int):<1> void
