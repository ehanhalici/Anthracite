#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"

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
(* The bytes of all rows: BMP_SIDE_MAX rows of BMP_STRIDE_MAX bytes (a size). *)
stadef BMP_AREA_MAX = BMP_SIDE_MAX * BMP_STRIDE_MAX

(* The header is read from a copy of the file's first BMP_HEADER_PAD_BYTES bytes; a byte at or past
   the file's capacity is 0, which is what the original out-of-capacity reads returned. Header
   words are therefore proven. *)
stadef BMP_HEADER_PAD_BYTES = 64

macdef BMP_HEADER_PAD_VALUE = 64

(* The first BMP_HEADER_PAD_BYTES bytes of the borrowed file, the bytes past its capacity zero. *)
fn bmp_header_copy{m:nat}(src: !BufN(m)):<1> BufN(BMP_HEADER_PAD_BYTES) = let
    val cap = bufn_capacity(src)
    val k = (
        if cap >= BMP_HEADER_PAD_VALUE then
            BMP_HEADER_PAD_VALUE
        else
            cap
    ): [k:nat | k <= BMP_HEADER_PAD_BYTES; k <= m] int(k)
    val d = bufn_make(BMP_HEADER_PAD_VALUE)
    val () = bufn_copy(d, 0, src, 0, k)
in
    d
end

fn hdr_byte{n:nat | n >= 64}{o:nat | o < 64}(src: !BufN(n), o: int(o)):<> [v:nat | v < 256] int(v) =
    bufn_get(src, o)

(* The 32-bit field at o, or None when its value lies outside lo .. hi: a word of the file is an int
   of no known range, so no one sees it before it is held to the range its reader states. The top
   byte carries the sign (two's complement), so the negative height of a top-down image is read. *)
fn hdr_field{n:nat | n >= 64}{o:nat | o + 4 <= 64}{lo,hi:int}(
    src: !BufN(n),
    o: int(o),
    lo: int(lo),
    hi: int(hi)
):<1> Option_vt([v:int | lo <= v; v <= hi] int(v)) = let
    val top = bufn_get(src, o + 3)
    val signed_top = (if top >= 128 then top - 256 else top): [t:int | ~128 <= t; t < 128] int(t)
    val v =
        bufn_get(src, o)
            + 256 * bufn_get(src, o + 1)
            + 65536 * bufn_get(src, o + 2)
            + 16777216 * signed_top
in
    if v < lo then
        None_vt()
    else if v <= hi then
        Some_vt(v)
    else
        None_vt()
end

(* The row of w 24-bit pixels padded to a multiple of 4 bytes: 4 * ceil(3w / 4), so it holds the
   3w pixel bytes. *)
fn bmp_stride{w:pos | w <= BMP_SIDE_MAX}(
    w: int(w)
):<> [s:pos | 3 * w <= s; s <= BMP_STRIDE_MAX] int(s) = 4 * ((3 * w + 3) / 4)

fun bmp_row
    {n:nat}
    {p0,w:nat | p0 + 3 * w <= n; w <= BMP_SIDE_MAX; p0 <= BMP_AREA_MAX}
    {x:nat | x <= w}
    .<w-x>.
(src: !BufN(n), dst: &Buf >> _, p0: int(p0), w: int(w), x: int(x)):<1> void =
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
        bmp_row(src, dst, p0, w, x + 1)
    end

(* The order the rows are stored in: a positive height is a bottom-up file. *)
datatype BmpRowOrder =
    | BottomUp
    | TopDown

(* The file row that holds output row y. *)
fn bmp_source_row{h:pos}{y:nat | y < h}(
    order: BmpRowOrder,
    h: int(h),
    y: int(y)
):<> [r:nat | r < h] int(r) =
    case+ order of
    | BottomUp() => h - 1 - y
    | TopDown() => y

(* x of w pixels of a row that lies wholly past the file's capacity: every byte is 0, which is what
   the original out-of-capacity reads returned, so each pixel is black and opaque. *)
fun bmp_row_zero{w:nat | w <= BMP_SIDE_MAX}{x:nat | x <= w} .<w-x>. (
    dst: &Buf >> _,
    w: int(w),
    x: int(x)
):<1> void =
    if x >= w then
        ()
    else let
        val () = append_rgba_pixel(dst, 0, 0, 0, 255)
    in
        bmp_row_zero(dst, w, x + 1)
    end

(* Row y of h. The first r file rows are in the rows' bytes: a row's first byte is srcy * stride,
   a variable-by-variable product bounded by BMP_AREA_MAX through arith_mul_bounded, and it ends
   within r * stride (row_fit), so every pixel read is proven. A file row at or past r starts at
   or past the bytes the file holds, so it is a row of zero bytes. *)
fun bmp_rows
    {n:nat}
    {w,h,r:nat | w <= BMP_SIDE_MAX; h <= BMP_SIDE_MAX; r <= h}
    {s:nat | 3 * w <= s; s <= BMP_STRIDE_MAX}
    {a:nat | a <= n}
    {y:nat | y <= h}
    .<h-y>.
(
    pfa: MUL(r, s, a) | rows: !BufN(n),
    dst: &Buf >> _,
    w: int(w),
    h: int(h),
    r: int(r),
    stride: int(s),
    order: BmpRowOrder,
    y: int(y)
):<1> void =
    if y >= h then
        ()
    else let
        val srcy = bmp_source_row(order, h, y)
        val () = (
            if srcy < r then let
                val (pf | row) = arith_mul_bounded{BMP_SIDE_MAX,BMP_STRIDE_MAX}(srcy, stride)
                prval () = mul_nat_nat_nat(pf)
                prval () = row_fit(pfa, pf)
            in
                bmp_row(rows, dst, row, w, 0)
            end else
                bmp_row_zero(dst, w, 0)
        )
    in
        bmp_rows(pfa | rows, dst, w, h, r, stride, order, y + 1)
    end

(* w * h pixels of 4 bytes: the product is bounded by BMP_SIDE_MAX^2, and positive. *)
fn bmp_pixel_bytes{w,h:pos | w <= BMP_SIDE_MAX; h <= BMP_SIDE_MAX}(
    w: int(w),
    h: int(h)
):<> [b:int | b >= 4] int(b) = let
    val (pf | area) = arith_mul_bounded{BMP_SIDE_MAX,BMP_SIDE_MAX}(w, h)
    prval () = mul_pos_pos_pos(pf)
in
    4 * area
end

(* The rejection: the reason (its line is written by the caller) and the empty buffer. *)
fn bmp_rejected():<1> Decoded =
    DecodedRejectedFor(LineBmpHeader(), buf_make(DECODE_BMP_BUFFER_INITIAL_BYTES))

(* The k bytes the rows can take from the file at off: what lies below its capacity, at most a.
   A row byte at or past the capacity stays 0, which is what the original out-of-capacity reads
   returned. *)
fn bmp_rows_available{m:nat}{o:nat | o <= m}{a:nat}(
    src: !BufN(m),
    off: int(o),
    a: int(a)
):<> [k:nat | k <= a; o + k <= m] int(k) = let
    val tail = bufn_capacity(src) - off
in
    (* clamp: the file holds tail bytes past off; the rows take at most a of them. *)
    if tail >= a then a else tail
end

(* The file rows that hold any of the k available bytes: ceil(k / stride), at most h. *)
fn bmp_rows_held{h,s:pos | h <= BMP_SIDE_MAX; s <= BMP_STRIDE_MAX}{k:nat | k <= BMP_AREA_MAX}(
    h: int(h),
    stride: int(s),
    k: int(k)
):<> [r:nat | r <= h] int(r) = let
    val q = quotient(k + stride - 1, stride)
in
    (* clamp: k <= h * stride, so q <= h; the bound is kept as a fact by the comparison. *)
    if q >= h then h else q
end

(* An accepted header: every bound the row arithmetic needs is a static fact. The r file rows that
   hold any byte of the file are copied once into a buffer of r * stride bytes (zero past the
   file's capacity), so no row needs a check of its own and the buffer is never larger than the
   file plus one row; the rows past r are zero rows. *)
fn bmp_decode_fit{m:nat}{w,h:pos | w <= BMP_SIDE_MAX; h <= BMP_SIDE_MAX}{o:nat | o <= m}(
    src: !BufN(m),
    w: int(w),
    h: int(h),
    off: int(o),
    order: BmpRowOrder
):<1> Decoded = let
    val stride = bmp_stride(w)
    val (pfh | area) = arith_mul_bounded{BMP_SIDE_MAX,BMP_STRIDE_MAX}(h, stride)
    prval () = mul_pos_pos_pos(pfh)
    val [k:int] k = bmp_rows_available(src, off, area)
    val r = bmp_rows_held(h, stride, k)
    val [a:int] (pfa | held) = arith_mul_bounded{BMP_SIDE_MAX,BMP_STRIDE_MAX}(r, stride)
    prval () = mul_nat_nat_nat(pfa)
    val rows = bufn_make(held + 1)
    (* clamp: k <= r * stride whenever r = ceil(k / stride); the copy takes no more than held. *)
    val take = (if k >= held then held else k): [t:nat | t <= k; t <= a] int(t)
    val () = bufn_copy(rows, 0, src, off, take)
    var dst = buf_make(bmp_pixel_bytes(w, h))
    val () = bmp_rows(pfa | rows, dst, w, h, r, stride, order, 0)
    val () = bufn_free(rows)
in
    DecodedPixels(w, h, dst)
end

(* Gate, last step: the pixel offset lies within the file (so it is a size), the bit depth is 24
   and the compression is none. *)
fn bmp_gate_offset{m:nat}{w,h:pos | w <= BMP_SIDE_MAX; h <= BMP_SIDE_MAX}(
    hdr: !BufN(BMP_HEADER_PAD_BYTES),
    src: !BufN(m),
    w: int(w),
    h: int(h),
    order: BmpRowOrder
):<1> Decoded = let
    val read_bits = hdr_byte(hdr, 28) + 256 * hdr_byte(hdr, 29)
in
    if read_bits <> 24 then
        bmp_rejected()
    else
        case+ hdr_field(hdr, 30, 0, 0) of
        | ~None_vt() => bmp_rejected()
        | ~Some_vt(_) => (
                case+ hdr_field(hdr, 10, 0, bufn_len(src)) of
                | ~None_vt() => bmp_rejected()
                | ~Some_vt(off) => bmp_decode_fit(src, w, h, off, order)
            )
end

(* Gate, second step: the height is a nonzero size within the bound; its sign is the row order. *)
fn bmp_gate_height{m:nat}{w:pos | w <= BMP_SIDE_MAX}(
    hdr: !BufN(BMP_HEADER_PAD_BYTES),
    src: !BufN(m),
    w: int(w)
):<1> Decoded =
    case+ hdr_field(hdr, 22, ~BMP_SIDE_MAX_VALUE, BMP_SIDE_MAX_VALUE) of
    | ~None_vt() => bmp_rejected()
    | ~Some_vt(h) =>
        if h > 0 then
            bmp_gate_offset(hdr, src, w, h, BottomUp())
        else if h < 0 then
            bmp_gate_offset(hdr, src, w, ~h, TopDown())
        else
            bmp_rejected()

(* Gate, first step: the width is a nonzero size within the bound. *)
fn decode_bmp_bn{m:nat}(hdr: !BufN(BMP_HEADER_PAD_BYTES), src: !BufN(m)):<1> Decoded =
    case+ hdr_field(hdr, 18, 1, BMP_SIDE_MAX_VALUE) of
    | ~None_vt() => bmp_rejected()
    | ~Some_vt(w) => bmp_gate_height(hdr, src, w)

implement decode_bmp_sized(src) = let
    val () = buf_index_borrow(src)
    val hdr = bmp_header_copy(src)
    val res = decode_bmp_bn(hdr, src)
    val () = bufn_free(hdr)
    val () = buf_unindex_borrow(src)
in
    res
end

(* The fixture's fields are single bytes: a 32-bit little-endian word with the other bytes zero. *)
fn push_le32_byte(b: &Buf >> _, v: Sample):<1> void = let
    val () = buf_push(b, v)
    val () = buf_push(b, 0)
    val () = buf_push(b, 0)
in
    buf_push(b, 0)
end

fn push_bmp_file_hdr(b: &Buf >> _):<1> void = let
    val () = buf_push(b, 66)
    val () = buf_push(b, 77)
    val () = push_le32_byte(b, 62)
    val () = push_le32_byte(b, 0)
    val () = push_le32_byte(b, 54)
in
end

fn push_bmp_info_hdr(b: &Buf >> _):<1> void = let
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

fn push_bmp_pixels(b: &Buf >> _):<1> void = let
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
