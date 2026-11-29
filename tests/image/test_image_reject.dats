#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "data_image/img_bmp.sats"
staload "data_image/img_png.sats"

(* Corrupt headers are rejected at the decoder entry: both dimensions come back
   zero, no pixels are produced and nothing leaks. The ctest entry fails when
   any "negative_bound" line is printed, so the rejection must not rely on the
   defensive clamp inside the loops. *)

fun push_le32(b: &Buf >> _, v: int): void = let
    val () = buf_push(b, imod(v, 256))
    val () = buf_push(b, imod(idiv(v, 256), 256))
    val () = buf_push(b, imod(idiv(v, 65536), 256))
in
    buf_push(b, imod(idiv(v, 16777216), 256))
end

fun push_le32_neg(b: &Buf >> _, v: int): void = let
    (* v < 0: two's complement as four little-endian bytes *)
    val u = iadd(v, 2147483647)
    val () = buf_push(b, imod(iadd(u, 1), 256))
    val () = buf_push(b, imod(idiv(iadd(u, 1), 256), 256))
    val () = buf_push(b, imod(idiv(iadd(u, 1), 65536), 256))
in
    buf_push(b, iadd(imod(idiv(iadd(u, 1), 16777216), 128), 128))
end

fun push_signed(b: &Buf >> _, v: int): void =
    if ilt(v, 0) then
        push_le32_neg(b, v)
    else
        push_le32(b, v)

fun push_zero_pad{n:nat} .<n>. (b: &Buf >> _, n: int(n)): void =
    if n <= 0 then
        ()
    else let
        val () = buf_push(b, 0)
    in
        push_zero_pad(b, n - 1)
    end

(* A 24-bit BMP with the given width, height, pixel offset and bit depth, 2 pixel rows of data. *)
fun make_bmp_with(w: int, h: int, off: int, bpp: int): Buf = let
    var b = buf_make(96)
    val () = buf_push(b, 66)
    val () = buf_push(b, 77)
    val () = push_le32(b, 70)
    val () = push_le32(b, 0)
    val () = push_signed(b, off)
    val () = push_le32(b, 40)
    val () = push_signed(b, w)
    val () = push_signed(b, h)
    val () = buf_push(b, 1)
    val () = buf_push(b, 0)
    val () = buf_push(b, imod(bpp, 256))
    val () = buf_push(b, 0)
    val () = push_zero_pad(b, 24)
    val () = push_zero_pad(b, 16)
in
    b
end

fun expect_reject_bmp(name: string, src: Buf): int = let
    val live = mem_live()
    var w: int = 123
    var h: int = 456
    val px = decode_bmp(src, w, h)
    val rejected = ieq(w, 0) andalso ieq(h, 0) andalso ieq(buf_len(px), 0)
    val () = buf_free(px)
    val ok = rejected andalso ieq(live, mem_live())
    val () = buf_free(src)
    val () = println!("case=", name, " rejected=", ok)
in
    if ok then 0 else 1
end

fun expect_accept_bmp(src: Buf): int = let
    var w: int = 0
    var h: int = 0
    val px = decode_bmp(src, w, h)
    val ok = ieq(w, 2) andalso ieq(h, 1) andalso igt(buf_len(px), 0)
    val () = buf_free(px)
    val () = buf_free(src)
    val () = println!("case=valid_bmp accepted=", ok)
in
    if ok then 0 else 1
end

fun expect_reject_png(name: string, src: Buf): int = let
    var w: int = 123
    var h: int = 456
    val px = decode_png(src, w, h)
    val rejected = ieq(w, 0) andalso ieq(h, 0) andalso ieq(buf_len(px), 0)
    val () = buf_free(px)
    val () = buf_free(src)
    val () = println!("case=", name, " rejected=", rejected)
in
    if rejected then 0 else 1
end

fun truncated_png{k:nat}(keep: int(k)): Buf = let
    val b = make_png()
    val () = buf_truncate(b, keep)
in
    b
end

implement main0() = let
    val e1 = expect_accept_bmp(make_bmp_with(2, 1, 54, 24))
    val e2 = expect_reject_bmp("bmp_negative_width", make_bmp_with(~5, 1, 54, 24))
    val e3 = expect_reject_bmp("bmp_zero_width", make_bmp_with(0, 1, 54, 24))
    val e4 = expect_reject_bmp("bmp_zero_height", make_bmp_with(2, 0, 54, 24))
    val e5 = expect_reject_bmp("bmp_offset_past_file", make_bmp_with(2, 1, 100000, 24))
    val e6 = expect_reject_bmp("bmp_negative_offset", make_bmp_with(2, 1, ~1, 24))
    val e7 = expect_reject_bmp("bmp_bad_bit_depth", make_bmp_with(2, 1, 54, 8))
    val e8 = expect_reject_bmp("bmp_huge_width", make_bmp_with(70000, 1, 54, 24))
    val e9 = expect_reject_png("png_truncated_chunk", truncated_png(40))
    val e10 = expect_reject_png("png_truncated_ihdr", truncated_png(20))
    val total = iadd(
        iadd(iadd(e1, e2), iadd(e3, e4)),
        iadd(iadd(e5, e6), iadd(iadd(e7, e8), iadd(e9, e10)))
    )
in
    if igt(total, 0) then exit(1) else ()
end
