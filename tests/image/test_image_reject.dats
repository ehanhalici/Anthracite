#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "./../support/test_decoded.hats"

staload "mem.sats"
#include "./../support/test_bytes.hats"

(* Corrupt headers are rejected at the decoder entry: both dimensions come back
   zero, no pixels are produced and nothing leaks. The ctest entry fails when
   any "negative_bound" line is printed, so the rejection must not rely on the
   defensive clamp inside the loops. *)

fun push_le32(b: &Buf >> _, v: int): void = let
    val () = buf_push(b, test_byte(v % 256))
    val () = buf_push(b, test_byte((v / 256) % 256))
    val () = buf_push(b, test_byte((v / 65536) % 256))
in
    buf_push(b, test_byte((v / 16777216) % 256))
end

fun push_le32_neg(b: &Buf >> _, v: int): void = let
    (* v < 0: two's complement as four little-endian bytes *)
    val u = v + 2147483647
    val () = buf_push(b, test_byte((u + 1) % 256))
    val () = buf_push(b, test_byte(((u + 1) / 256) % 256))
    val () = buf_push(b, test_byte(((u + 1) / 65536) % 256))
in
    buf_push(b, test_byte((((u + 1) / 16777216) % 128) + 128))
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
    val () = buf_push(b, test_byte(bpp % 256))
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

(* A 2x32 24-bit BMP whose data ends inside its second pixel row: the first row is bytes 1..8, the
   second has 9, 10, 11 and nothing more. The buffer is zeroed first and never grows, so every
   byte past the data up to the capacity (200) is 0 and the rows from the 19th on lie past the
   capacity: the decoder keeps the image, the missing bytes are black and every alpha is 255. *)
fun make_bmp_truncated(): Buf = let
    var b = buf_make(200)
    val () = buf_zero(b)
    val () = buf_push(b, 66)
    val () = buf_push(b, 77)
    val () = push_le32(b, 70)
    val () = push_le32(b, 0)
    val () = push_le32(b, 54)
    val () = push_le32(b, 40)
    val () = push_le32(b, 2)
    val () = push_le32(b, 32)
    val () = buf_push(b, 1)
    val () = buf_push(b, 0)
    val () = buf_push(b, 24)
    val () = buf_push(b, 0)
    val () = push_zero_pad(b, 24)

    fun push_from{k,n:nat | k <= n} .<n-k>. (b: &Buf >> _, k: int(k), n: int(n)): void =
        if k >= n then
            ()
        else let
            val () = buf_push(b, test_byte(k + 1))
        in
            push_from(b, k + 1, n)
        end

    val () = push_from(b, 0, 11)
in
    b
end

(* The bottom-up rows: output row 31 is file row 0 (1..8), row 30 is file row 1 (9, 10, 11 then
   zeros), the rest are zero rows or rows past the capacity (black); a pixel is its bytes
   reversed. *)
fun expect_truncated_bmp(): int = let
    val src = make_bmp_truncated()
    val cap_fixed = ieq(buf_cap(src), 200) andalso ieq(buf_len(src), 65)
    var w: int = 0
    var h: int = 0
    val px = decode_bmp(src, w, h)

    (* byte i of pixel i / 4: alpha 255; the first of the pixel's three file bytes (9, absent, 1,
       4 in the last two rows) gives its reversed bytes. *)
    fun want(i: int): int = let
        val c = i % 4
        val first = (
            if i < 240 then
                0
            else if i < 244 then
                9
            else if i < 248 then
                0
            else if i < 252 then
                1
            else
                4
        ): int
    in
        if c = 3 then
            255
        else if first = 0 then
            0
        else
            first + 2 - c
    end

    fun same{i:nat | i <= 256} .<256-i>. (px: !Buf, i: int(i)): bool =
        if i >= 256 then
            true
        else
            buf_byte_is(px, i, test_byte(want(i))) andalso same(px, i + 1)

    val ok =
        cap_fixed
            andalso ieq(w, 2)
            andalso ieq(h, 32)
            andalso ieq(buf_len(px), 256)
            andalso same(px, 0)
    val () = buf_free(px)
    val () = buf_free(src)
    val () = println!("case=bmp_truncated_rows accepted=", ok)
in
    if ok then 0 else 1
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
    val e11 = expect_truncated_bmp()
    val total = ((e1 + e2) + (e3 + e4)) + ((e5 + e6) + ((e7 + e8) + (e9 + e10))) + e11
in
    if igt(total, 0) then exit(1) else ()
end
