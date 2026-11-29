#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef DECODE_BMP_BUFFER_INITIAL_BYTES = 4

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "data_image/img_common.sats"
staload "data_image/img_bmp.sats"

fun nat_of(x: int): [m:nat] int(m) = let
    val i = airlock_int(x)
in
    if i >= 0 then
        i
    else let
        val () = println!("event=bmp_decode status=rejected reason=negative_bound")
    in
        0
    end
end

fun pow2_loop{n:nat} .<n>. (n: int(n), acc: int): int =
    if n <= 0 then
        acc
    else
        pow2_loop(n - 1, imul(acc, 2))

fun pow2(n: int): int = pow2_loop(nat_of(n), 1)

fun ishl(a: int, n: int): int = imul(a, pow2(n))

fun ishr(a: int, n: int): int = if n <= 0 then a else idiv(a, ishl(1, n))

fun iand(a: int, n: int): int = anth_iand(a, n)

fun lnot3(w: int): int = iand(iadd(imul(w, 3), 3), isub(0, 4))

(* Fields of a hostile header are only combined once the size is accepted.
   decode_bmp_bn checks width, height, pixel offset (within the file), bit depth
   and compression before any loop runs, so no negative bound reaches nat_of. *)
fun bmp_stride(w: int): int = if ile(w, 8192) then lnot3(w) else 0

(* The decoder works on an owned copy of the input whose capacity is at least
   BMP_HEADER_PAD_BYTES; the bytes the copy adds are 0, which is what the
   original out-of-capacity reads returned. Header words are therefore proven. *)
macdef BMP_HEADER_PAD_BYTES = 64

fun bmp_copy_in(src: !Buf): Buf = buf_clone(src, BMP_HEADER_PAD_BYTES)

fun hdr_byte{n:nat | n >= 64}{o:nat | o < 64}(src: !BufN(n), o: int(o)): int = bufn_get(src, o)

(* Two's complement: the top byte carries the sign, so a negative field (a
   top-down height) is representable and no product leaves the int range. *)
fun hdr_le32{n:nat | n >= 64}{o:nat | o + 4 <= 64}(src: !BufN(n), o: int(o)): int = let
    val top = bufn_get(src, o + 3)
    val signed_top = if top >= 128 then isub(top, 256) else top
in
    iadd(
        bufn_get(src, o),
        iadd(
            ishl(bufn_get(src, o + 1), 8),
            iadd(ishl(bufn_get(src, o + 2), 16), imul(signed_top, 16777216))
        )
    )
end

(* Bytes outside the file read as 0. Used only by rows that leave the file. *)
fun bmp_byte_or_zero{n:nat}(src: !BufN(n), p: int): int = let
    val q = airlock_int(p)
in
    if q >= 0 then (
        if q < bufn_capacity(src) then
            bufn_get(src, q)
        else
            0
    ) else
        0
end

fun bmp_row_slow{n:nat}{w:nat}{x:nat | x <= w} .<w-x>. (
    src: !BufN(n),
    dst: &Buf >> _,
    p0: int,
    w: int(w),
    x: int(x)
): void =
    if x >= w then
        ()
    else let
        val p = iadd(p0, imul(x, 3))
        val () = append_rgba_pixel(
            dst,
            bmp_byte_or_zero(src, iadd(p, 2)),
            bmp_byte_or_zero(src, iadd(p, 1)),
            bmp_byte_or_zero(src, p),
            255
        )
    in
        bmp_row_slow(src, dst, p0, w, x + 1)
    end

fun bmp_row_fast{n:nat}{p0,w:nat | p0 + 3 * w <= n}{x:nat | x <= w} .<w-x>. (
    src: !BufN(n),
    dst: &Buf >> _,
    p0: int(p0),
    w: int(w),
    x: int(x)
): void =
    if x >= w then
        ()
    else let
        val () = append_rgba_pixel(
            dst,
            bufn_get(src, p0 + 3 * x + 2),
            bufn_get(src, p0 + 3 * x + 1),
            bufn_get(src, p0 + 3 * x),
            255
        )
    in
        bmp_row_fast(src, dst, p0, w, x + 1)
    end

(* One span check per row: the 3 * w bytes at p0. *)
fun bmp_row{n:nat}{w:nat}(src: !BufN(n), dst: &Buf >> _, p0: int, w: int(w)): void = let
    val q = airlock_int(p0)
in
    if q >= 0 then (
        if q + 3 * w <= bufn_capacity(src) then
            bmp_row_fast(src, dst, q, w, 0)
        else
            bmp_row_slow(src, dst, p0, w, 0)
    ) else
        bmp_row_slow(src, dst, p0, w, 0)
end

fun bmp_rows{n:nat}{w,h:nat}{y:nat | y <= h} .<h-y>. (
    src: !BufN(n),
    dst: &Buf >> _,
    w: int(w),
    h: int(h),
    off: int,
    stride: int,
    bottom: Toggle,
    y: int(y)
): void =
    if y >= h then
        ()
    else let
        val srcy = if is_on(bottom) then isub(isub(h, 1), y) else y
        val () = bmp_row(src, dst, iadd(off, imul(srcy, stride)), w)
    in
        bmp_rows(src, dst, w, h, off, stride, bottom, y + 1)
    end

fun bmp_px{n:nat}(
    src: !BufN(n),
    dst: &Buf >> _,
    w: int,
    h: int,
    off: int,
    stride: int,
    bottom: Toggle
): void = let
    val ww = airlock_int(w)
    val hh = airlock_int(h)
in
    if ww < 0 then
        ()
    else if hh < 0 then
        ()
    else
        bmp_rows(src, dst, ww, hh, off, stride, bottom, 0)
end

fun bmp_store_size(fit: Toggle, w: int, h: int, wout: &int >> _, hout: &int >> _): void = let
    val wo = if is_on(fit) then w else 0
    val ho = if is_on(fit) then h else 0
    val () = wout := wo
    val () = hout := ho
in
end

fun decode_bmp_bn{n:nat | n >= 64}(src: !BufN(n), wout: &int >> _, hout: &int >> _): Buf = let
    val w = hdr_le32(src, 18)
    val h0 = imax(hdr_le32(src, 22), ~2147483647)
    val bottom = igt(h0, 0)
    val h = iabs(h0)
    val off0 = hdr_le32(src, 10)
    val off = imin(off0, bufn_capacity(src))
    val read_bits = iadd(hdr_byte(src, 28), ishl(hdr_byte(src, 29), 8))
    val stride = bmp_stride(w)
    val fit =
        igt(w, 0)
            andalso igt(h, 0)
            andalso ile(w, 8192)
            andalso ile(h, 8192)
            andalso ige(off0, 0)
            andalso ile(off0, bufn_len(src))
            andalso ieq(read_bits, 24)
            andalso ieq(hdr_le32(src, 30), 0)
    var dst = buf_make(if fit then imax(4, imul(imul(w, h), 4)) else 4)
    val () =
        bmp_px(src, dst, if fit then w else 0, if fit then h else 0, off, stride, toggle_of(bottom))
    val () = bmp_store_size(toggle_of(fit), w, h, wout, hout)
in
    if fit then
        dst
    else let
        val () = println!("event=bmp_decode status=rejected reason=invalid_header_field")
        val () = buf_free(dst)
    in
        buf_make(DECODE_BMP_BUFFER_INITIAL_BYTES)
    end
end

fun decode_bmp_open{n:nat}(cp: !BufN(n), wout: &int >> _, hout: &int >> _): Buf =
    if bufn_capacity(cp) >= BMP_HEADER_PAD_BYTES then
        decode_bmp_bn(cp, wout, hout)
    else let
        val () = wout := 0
        val () = hout := 0
    in
        buf_make(DECODE_BMP_BUFFER_INITIAL_BYTES)
    end

implement decode_bmp(src, wout, hout) = let
    var cp: Buf = bmp_copy_in(src)
    val () = buf_index_var(cp)
    val res = decode_bmp_open(cp, wout, hout)
    val () = buf_unindex_var(cp)
    val () = buf_free(cp)
in
    res
end

fun push_le32(b: &Buf >> _, v: int): void = let
    val () = buf_push(b, iand(v, 255))
    val () = buf_push(b, iand(ishr(v, 8), 255))
    val () = buf_push(b, iand(ishr(v, 16), 255))
in
    buf_push(b, iand(ishr(v, 24), 255))
end

fun push_bmp_file_hdr(b: &Buf >> _): void = let
    val () = buf_push(b, 66)
    val () = buf_push(b, 77)
    val () = push_le32(b, 62)
    val () = push_le32(b, 0)
    val () = push_le32(b, 54)
in
end

fun push_bmp_info_hdr(b: &Buf >> _): void = let
    val () = push_le32(b, 40)
    val () = push_le32(b, 2)
    val () = push_le32(b, 1)
    val () = buf_push(b, 1)
    val () = buf_push(b, 0)
    val () = buf_push(b, 24)
    val () = buf_push(b, 0)
    val () = push_le32(b, 0)
    val () = push_le32(b, 0)
    val () = push_le32(b, 0)
    val () = push_le32(b, 0)
    val () = push_le32(b, 0)
    val () = push_le32(b, 0)
in
end

fun push_bmp_pixels(b: &Buf >> _): void = let
    val () = buf_push(b, 30)
    val () = buf_push(b, 20)
    val () = buf_push(b, 10)
    val () = buf_push(b, 30)
    val () = buf_push(b, 20)
    val () = buf_push(b, 10)
    val () = buf_push(b, 0)
    val () = buf_push(b, 0)
in
end

implement make_bmp() = let
    var b = buf_make(80)
    val () = push_bmp_file_hdr(b)
    val () = push_bmp_info_hdr(b)
    val () = push_bmp_pixels(b)
in
    b
end
