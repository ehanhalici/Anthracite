#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef DECODE_BMP_BUFFER_INITIAL_BYTES = 4

staload "mem.sats"
staload "airlock.sats"
staload "data_image/img_common.sats"
staload "data_image/img_bmp.sats"

(* The bounds of an accepted image. The header is read once, at the gate
   (decode_bmp_bn, bmp_gate_height, bmp_gate_offset); after it every width, height, offset and
   stride is a static fact, so the arithmetic below is proven (foundation/arith.sats) and the
   pixel loops carry no check of their own. *)
stadef BMP_SIDE_MAX = 8192

macdef BMP_SIDE_MAX_VALUE = 8192

(* A 24-bit row of BMP_SIDE_MAX pixels padded to 4 bytes is at most 3 * BMP_SIDE_MAX + 3 bytes. *)
stadef BMP_STRIDE_MAX = 24579
(* The first byte of any row: the pixel offset (a size, within the file) plus the last row's start. *)
stadef BMP_ROW_START_MAX = SZ_MAX + BMP_SIDE_MAX * BMP_STRIDE_MAX

(* The decoder works on an owned copy of the input whose capacity is at least
   BMP_HEADER_PAD_BYTES; the bytes the copy adds are 0, which is what the
   original out-of-capacity reads returned. Header words are therefore proven. *)
stadef BMP_HEADER_PAD_BYTES = 64

macdef BMP_HEADER_PAD_VALUE = 64

(* A copy of the borrowed file: capacity max(capacity, BMP_HEADER_PAD_BYTES), the same length and
   bytes, the rest zero. The capacity is a static fact of the result. *)
fun bmp_pad_copy{m:nat}(src: !BufN(m)): [n:nat | n >= BMP_HEADER_PAD_BYTES] BufN(n) = let
    val cap = bufn_capacity(src)
    val room = (
        if cap >= BMP_HEADER_PAD_VALUE then
            cap
        else
            BMP_HEADER_PAD_VALUE
    ): [r:int | r >= BMP_HEADER_PAD_BYTES; r >= m; r <= SZ_MAX] int(r)
    val d = bufn_make(room)
    val () = bufn_copy(d, 0, src, 0, cap)
    val () = bufn_set_len(d, bufn_len(src))
in
    d
end

fun hdr_byte{n:nat | n >= 64}{o:nat | o < 64}(src: !BufN(n), o: int(o)): [v:nat | v < 256] int(v) =
    bufn_get(src, o)

(* Two's complement: the top byte carries the sign, so a negative field (a
   top-down height) is representable; the sum of the four scaled bytes is
   proven to stay in the int range. *)
fun hdr_le32{n:nat | n >= 64}{o:nat | o + 4 <= 64}(src: !BufN(n), o: int(o)): I32 = let
    val top = bufn_get(src, o + 3)
    val signed_top = (if top >= 128 then top - 256 else top): [t:int | ~128 <= t; t < 128] int(t)
in
    bufn_get(src, o)
        + 256 * bufn_get(src, o + 1)
        + 65536 * bufn_get(src, o + 2)
        + 16777216 * signed_top
end

(* The row of w 24-bit pixels padded to a multiple of 4 bytes: 4 * ceil(3w / 4). *)
fun bmp_stride{w:nat | w <= BMP_SIDE_MAX}(w: int(w)): [s:nat | s <= BMP_STRIDE_MAX] int(s) =
    4 * ((3 * w + 3) / 4)

(* Bytes outside the file read as 0. Used only by rows that leave the file. *)
fun bmp_byte_or_zero{n:nat}{p:nat}(src: !BufN(n), p: int(p)): [v:nat | v < 256] int(v) =
    if p < bufn_capacity(src) then
        bufn_get(src, p)
    else
        0

(* Pixel x of the row at p0: p0 + 3x + 2 stays below p0 + 3w, which fits an int. *)
fun bmp_row_slow
    {n:nat}
    {p0,w:nat | w <= BMP_SIDE_MAX; p0 <= BMP_ROW_START_MAX}
    {x:nat | x <= w}
    .<w-x>.
(src: !BufN(n), dst: &Buf >> _, p0: int(p0), w: int(w), x: int(x)): void =
    if x >= w then
        ()
    else let
        val p = p0 + 3 * x
        val () = append_rgba_pixel(
            dst,
            bmp_byte_or_zero(src, p + 2),
            bmp_byte_or_zero(src, p + 1),
            bmp_byte_or_zero(src, p),
            255
        )
    in
        bmp_row_slow(src, dst, p0, w, x + 1)
    end

fun bmp_row_fast
    {n:nat}
    {p0,w:nat | p0 + 3 * w <= n; w <= BMP_SIDE_MAX; p0 <= BMP_ROW_START_MAX}
    {x:nat | x <= w}
    .<w-x>.
(src: !BufN(n), dst: &Buf >> _, p0: int(p0), w: int(w), x: int(x)): void =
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
fun bmp_row{n:nat}{p0,w:nat | w <= BMP_SIDE_MAX; p0 <= BMP_ROW_START_MAX}(
    src: !BufN(n),
    dst: &Buf >> _,
    p0: int(p0),
    w: int(w)
): void =
    if p0 + 3 * w <= bufn_capacity(src) then
        bmp_row_fast(src, dst, p0, w, 0)
    else
        bmp_row_slow(src, dst, p0, w, 0)

(* The order the rows are stored in: a positive height is a bottom-up file. *)
datatype BmpRowOrder =
    | BottomUp
    | TopDown

(* The file row that holds output row y. *)
fun bmp_source_row{h:pos}{y:nat | y < h}(
    order: BmpRowOrder,
    h: int(h),
    y: int(y)
): [r:nat | r < h] int(r) =
    case+ order of
    | BottomUp() => h - 1 - y
    | TopDown() => y

(* Row y of h; its first byte is off + srcy * stride, a variable-by-variable
   product bounded by BMP_SIDE_MAX * BMP_STRIDE_MAX through arith_mul_bounded. *)
fun bmp_rows
    {n:nat}
    {w,h:nat | w <= BMP_SIDE_MAX; h <= BMP_SIDE_MAX}
    {s:nat | s <= BMP_STRIDE_MAX}
    {o:nat | o <= SZ_MAX}
    {y:nat | y <= h}
    .<h-y>.
(
    src: !BufN(n),
    dst: &Buf >> _,
    w: int(w),
    h: int(h),
    off: int(o),
    stride: int(s),
    order: BmpRowOrder,
    y: int(y)
): void =
    if y >= h then
        ()
    else let
        val srcy = bmp_source_row(order, h, y)
        val (pf | row) = arith_mul_bounded{BMP_SIDE_MAX,BMP_STRIDE_MAX}(srcy, stride)
        prval () = mul_nat_nat_nat(pf)
        val () = bmp_row(src, dst, off + row, w)
    in
        bmp_rows(src, dst, w, h, off, stride, order, y + 1)
    end

(* w * h pixels of 4 bytes: the product is bounded by BMP_SIDE_MAX^2, and positive. *)
fun bmp_pixel_bytes{w,h:pos | w <= BMP_SIDE_MAX; h <= BMP_SIDE_MAX}(
    w: int(w),
    h: int(h)
): [b:int | b >= 4] int(b) = let
    val (pf | area) = arith_mul_bounded{BMP_SIDE_MAX,BMP_SIDE_MAX}(w, h)
    prval () = mul_pos_pos_pos(pf)
in
    4 * area
end

fun bmp_rejected(wout: &int >> _, hout: &int >> _): Buf = let
    val () = println!("event=bmp_decode status=rejected reason=invalid_header_field")
    val () = wout := 0
    val () = hout := 0
in
    buf_make(DECODE_BMP_BUFFER_INITIAL_BYTES)
end

(* An accepted header: every bound the row arithmetic needs is a static fact. *)
fun bmp_decode_fit{n:nat}{w,h:pos | w <= BMP_SIDE_MAX; h <= BMP_SIDE_MAX}{o:nat | o <= SZ_MAX}(
    src: !BufN(n),
    w: int(w),
    h: int(h),
    off: int(o),
    order: BmpRowOrder,
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    var dst = buf_make(bmp_pixel_bytes(w, h))
    val () = bmp_rows(src, dst, w, h, off, bmp_stride(w), order, 0)
    val () = wout := w
    val () = hout := h
in
    dst
end

(* Gate, last step: the pixel offset lies within the file (so it is a size), the bit depth is 24
   and the compression is none. *)
fun bmp_gate_offset
    {n:nat | n >= BMP_HEADER_PAD_BYTES}
    {w,h:pos | w <= BMP_SIDE_MAX; h <= BMP_SIDE_MAX}
(
    src: !BufN(n),
    w: int(w),
    h: int(h),
    order: BmpRowOrder,
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    val off = hdr_le32(src, 10)
    val read_bits = hdr_byte(src, 28) + 256 * hdr_byte(src, 29)
in
    if off < 0 then
        bmp_rejected(wout, hout)
    else if off > bufn_len(src) then
        bmp_rejected(wout, hout)
    else if read_bits <> 24 then
        bmp_rejected(wout, hout)
    else if hdr_le32(src, 30) <> 0 then
        bmp_rejected(wout, hout)
    else
        bmp_decode_fit(src, w, h, off, order, wout, hout)
end

(* Gate, second step: the height is a nonzero size within the bound; its sign is the row order.
   The magnitude of a negative height is taken after its bound is known (INT_MIN is rejected). *)
fun bmp_gate_height{n:nat | n >= BMP_HEADER_PAD_BYTES}{w:pos | w <= BMP_SIDE_MAX}(
    src: !BufN(n),
    w: int(w),
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    val h0 = hdr_le32(src, 22)
in
    if h0 > 0 then (
        if h0 > BMP_SIDE_MAX_VALUE then
            bmp_rejected(wout, hout)
        else
            bmp_gate_offset(src, w, h0, BottomUp(), wout, hout)
    ) else if h0 < 0 then (
        if h0 < ~8192 then
            bmp_rejected(wout, hout)
        else
            bmp_gate_offset(src, w, ~h0, TopDown(), wout, hout)
    ) else
        bmp_rejected(wout, hout)
end

(* Gate, first step: the width is a nonzero size within the bound. *)
fun decode_bmp_bn{n:nat | n >= BMP_HEADER_PAD_BYTES}(
    src: !BufN(n),
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    val w = hdr_le32(src, 18)
in
    if w <= 0 then
        bmp_rejected(wout, hout)
    else if w > BMP_SIDE_MAX_VALUE then
        bmp_rejected(wout, hout)
    else
        bmp_gate_height(src, w, wout, hout)
end

implement decode_bmp(src, wout, hout) = let
    val () = buf_index_borrow(src)
    val cp = bmp_pad_copy(src)
    val () = buf_unindex_borrow(src)
    val res = decode_bmp_bn(cp, wout, hout)
    val () = bufn_free(cp)
in
    res
end

(* The fixture's fields are single bytes: a 32-bit little-endian word with the other bytes zero. *)
fun push_le32_byte(b: &Buf >> _, v: int): void = let
    val () = buf_push(b, v)
    val () = buf_push(b, 0)
    val () = buf_push(b, 0)
in
    buf_push(b, 0)
end

fun push_bmp_file_hdr(b: &Buf >> _): void = let
    val () = buf_push(b, 66)
    val () = buf_push(b, 77)
    val () = push_le32_byte(b, 62)
    val () = push_le32_byte(b, 0)
    val () = push_le32_byte(b, 54)
in
end

fun push_bmp_info_hdr(b: &Buf >> _): void = let
    val () = push_le32_byte(b, 40)
    val () = push_le32_byte(b, 2)
    val () = push_le32_byte(b, 1)
    val () = buf_push(b, 1)
    val () = buf_push(b, 0)
    val () = buf_push(b, 24)
    val () = buf_push(b, 0)
    val () = push_le32_byte(b, 0)
    val () = push_le32_byte(b, 0)
    val () = push_le32_byte(b, 0)
    val () = push_le32_byte(b, 0)
    val () = push_le32_byte(b, 0)
    val () = push_le32_byte(b, 0)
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
