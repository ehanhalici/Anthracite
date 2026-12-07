#include "common.hats"
#include "foundation/units.hats"

(* JPEG Marker byte definitions *)
macdef JPG_MARK_PREFIX = 255
macdef JPG_MARK_SOF0 = 192 (* 0xC0: Baseline DCT *)
macdef JPG_MARK_SOF1 = 193 (* 0xC1: Extended sequential DCT *)
macdef JPG_MARK_SOF2 = 194 (* 0xC2: Progressive DCT *)
macdef JPG_MARK_DHT = 196 (* 0xC4: Define Huffman Table *)
macdef JPG_MARK_RST0 = 208 (* 0xD0: Restart marker 0 *)
macdef JPG_MARK_RST7 = 215 (* 0xD7: Restart marker 7 *)
macdef JPG_MARK_SOI = 216 (* 0xD8: Start of Image *)
macdef JPG_MARK_EOI = 217 (* 0xD9: End of Image *)
macdef JPG_MARK_SOS = 218 (* 0xDA: Start of Scan *)
macdef JPG_MARK_DQT = 219 (* 0xDB: Define Quantization Table *)
macdef JPG_MARK_DNL = 220 (* 0xDC: Define Number of Lines *)
macdef JPG_MARK_DRI = 221 (* 0xDD: Define Restart Interval *)
macdef JPG_MARK_APP0 = 224 (* 0xE0: JFIF APP0 *)
macdef JPG_MARK_APP14 = 238 (* 0xEE: Adobe APP14 *)
macdef JPG_MARK_COM = 254 (* 0xFE: Comment *)
macdef JPG_MARK_NONE = 255

(* Structural and sizing limits *)
macdef JPG_FAST_BITS = 9
macdef JPG_FAST_BITS_SIZE = 512
macdef JPG_FAST_BITS_MASK = 511
macdef JPG_HUFF_SYMBOLS = 256
macdef JPG_HUFF_MAX_SIZES = 17
macdef JPG_DCT_BLOCK_SIZE = 64
macdef JPG_BLOCK_SIDE_PIXELS = 8
macdef JPG_MAX_COMPONENTS = 4
macdef JPG_MAX_TABLES = 4
macdef JPG_MAX_DIM_PIXELS = 8192
macdef JPG_MAX_TOTAL_PIXELS = 1048576
macdef JPG_COLOR_CHANNELS = 4
macdef JPG_MAX_SAMPLE_FACTOR = 4
macdef JPG_MAX_SUCCESSIVE_BITS = 13

(* Range guards for values that come out of the entropy-coded stream (BUG-047).
   JPG_COEF_MAX: a quantized coefficient (DC after prediction, AC after the
   successive-approximation shift) is a 16-bit signed value, |c| <= 2^15 - 1
   (the range stb stores in a short). Every sum or shift of such values below
   stays far inside int: |dc| + |diff| <= 65534; 32767 << 13 < 2^28.
   JPG_DEQ_MAX: the dequantized coefficient fed to the IDCT. 8-bit-sample
   blocks give |F| <= 1024 (DC) and < 1000 (AC) before quantization error, so
   2048 leaves a factor of two. The IDCT below is exact integer arithmetic:
   with every input |d| <= B the largest intermediate in either pass is
   30610 * B (the L1 norm of the widest butterfly output, see idct_calc_even /
   idct_calc_odd), the column pass emits |v| <= 30610*B/1024 + 1, and the row
   pass adds the 2^24 bias: 30610*(30610*B/1024 + 1) + 16842752 < 2^31 holds up
   to B = 2328. B = 2048 gives 1.89e9 < 2147483647. *)
macdef JPG_COEF_MAX = 32767
macdef JPG_DEQ_MAX = 2048
macdef JPG_ADOBE_UNKNOWN = ~1
macdef JPG_ADOBE_CMYK_OR_RGB = 0
macdef JPG_ADOBE_YCCK = 2
macdef JPG_JFIF_TAG_BYTES = 5
macdef JPG_ADOBE_PAYLOAD_BYTES = 12
macdef JPG_ADOBE_TRANSFORM_OFFSET = 11

(* Bitwise integer helper functions *)
fun iand(a: int, b: int): int = anth_iand(a, b)

fun ior(a: int, b: int): int =
    g0uint2int_uint_int(g0uint_lor(g0int2uint_int_uint(a), g0int2uint_int_uint(b)))

fun ixor(a: int, b: int): int =
    g0uint2int_uint_int(g0uint_lxor(g0int2uint_int_uint(a), g0int2uint_int_uint(b)))

fun ishl(a: int, n: int): int = let
    val k = airlock_int(n)
in
    if k < 0 then
        0
    else if k >= 32 then
        0
    else
        g0uint2int_uint_int(g0uint_lsl(g0int2uint_int_uint(a), k))
end

fun ishr(a: int, n: int): int = let
    val k = airlock_int(n)
in
    if k < 0 then
        0
    else if k >= 32 then
        0
    else
        g0uint2int_uint_int(g0uint_lsr(g0int2uint_int_uint(a), k))
end

fun ashr(a: int, n: int): int = let
    val k = airlock_int(n)
in
    if k < 0 then
        a
    else if k >= 31 then
        (if ilt(a, 0) then ~1 else 0)
    else
        g0int_asr(a, k)
end

fun clamp255(x: int): int =
    if ilt(x, 0) then
        0
    else if igt(x, 255) then
        255
    else
        x

fun bmask(n: int): int =
    if ieq(n, 0) then
        0
    else if ieq(n, 1) then
        1
    else if ieq(n, 2) then
        3
    else if ieq(n, 3) then
        7
    else if ieq(n, 4) then
        15
    else if ieq(n, 5) then
        31
    else if ieq(n, 6) then
        63
    else if ieq(n, 7) then
        127
    else if ieq(n, 8) then
        255
    else if ieq(n, 9) then
        511
    else if ieq(n, 10) then
        1023
    else if ieq(n, 11) then
        2047
    else if ieq(n, 12) then
        4095
    else if ieq(n, 13) then
        8191
    else if ieq(n, 14) then
        16383
    else if ieq(n, 15) then
        32767
    else if ieq(n, 16) then
        65535
    else
        0

fun jbias(n: int): int =
    if ieq(n, 0) then
        0
    else if ieq(n, 1) then
        ~1
    else if ieq(n, 2) then
        ~3
    else if ieq(n, 3) then
        ~7
    else if ieq(n, 4) then
        ~15
    else if ieq(n, 5) then
        ~31
    else if ieq(n, 6) then
        ~63
    else if ieq(n, 7) then
        ~127
    else if ieq(n, 8) then
        ~255
    else if ieq(n, 9) then
        ~511
    else if ieq(n, 10) then
        ~1023
    else if ieq(n, 11) then
        ~2047
    else if ieq(n, 12) then
        ~4095
    else if ieq(n, 13) then
        ~8191
    else if ieq(n, 14) then
        ~16383
    else if ieq(n, 15) then
        ~32767
    else
        0

(* Every read position of the input is a natural below this: a stream position
   (at most the input length, an Sz) plus a marker length or a fixed header
   offset (each at most 2^16). *)
stadef JPG_READ_MAX = SZ_MAX + 262144

(* The input length: an Sz (the decoder's copy of the input is a Buf). *)
sortdef jpg_len = {n:nat | n <= SZ_MAX}

typedef JpgByte = [v:nat | v < 256] int(v)
typedef JpgWord16 = [v:nat | v < 65536] int(v)

(* The frame header (SOF) and scan header (SOS) gates below turn the header
   fields into typed facts once; the decoder reads them from JpgHeader with no
   re-check. Bounds of an accepted frame: *)
stadef JPG_SIDE_MAX = 8192
(* MCUs per row or column: ceil(8192 / 8). *)
stadef JPG_MCU_MAX = 1024
(* A component plane is whole MCUs: mcu count * factor * 8 samples per side, at
   most 8208 (8192 rounded up to 24-sample MCUs). *)
stadef JPG_PLANE_SIDE_MAX = 8208
(* One plane: 8208 * 8208 bytes; four planes: JPG_PLANES_MAX. *)
stadef JPG_PLANE_MAX = 67371264
stadef JPG_PLANES_MAX = 269485056
(* The first sample column or row of a block inside its plane: below
   4096 blocks of 8. *)
stadef JPG_PIXEL_MAX = 32760
(* The first byte of a block's samples in the planes buffer. *)
stadef JPG_BLOCK_OFF_MAX = JPG_PLANES_MAX + JPG_PIXEL_MAX * JPG_PLANE_SIDE_MAX + JPG_PIXEL_MAX
(* A block column or row inside a component (bx = mcu * factor + x). *)
stadef JPG_BLOCK_MAX = 4095

typedef JpgSide = [v:int | 1 <= v; v <= JPG_SIDE_MAX] int(v)
typedef JpgFactor = [v:int | 1 <= v; v <= 4] int(v)
typedef JpgSel = [v:nat | v < 4] int(v)
typedef JpgCount = [v:int | 1 <= v; v <= 4] int(v)
typedef JpgNibble = [v:nat | v < 16] int(v)
typedef JpgMcuCount = [v:int | 1 <= v; v <= JPG_MCU_MAX] int(v)
typedef JpgPlaneSide = [v:int | 8 <= v; v <= JPG_PLANE_SIDE_MAX] int(v)
typedef JpgPlaneOff = [v:nat | v <= JPG_PLANES_MAX] int(v)
(* The first byte of a sample row inside the planes buffer. *)
stadef JPG_ROW_OFF_MAX = JPG_PLANES_MAX + JPG_SIDE_MAX * JPG_PLANE_SIDE_MAX
typedef JpgRowOff = [v:nat | v <= JPG_ROW_OFF_MAX] int(v)

(* The decoder reads an owned copy of the input; a byte at or past its capacity
   reads as 0 (a truncated file fails its own validation). *)
fun src_byte{c:nat}{p:nat}(src: !BufN(c), p: int(p)): JpgByte =
    if p < bufn_capacity(src) then
        bufn_get(src, p)
    else
        0

fun be16_at{c:nat}{p:nat | p < JPG_READ_MAX}(b: !BufN(c), p: int(p)): JpgWord16 =
    256 * src_byte(b, p) + src_byte(b, p + 1)

(* Defense only: every marker length, dimension and count is a non-negative byte
   read checked against the file (SOF, SOS, DHT, DQT, DRI, APPn), so no negative
   bound reaches here. If one did, it is recorded and the loop runs zero times;
   loop counters are naturals, so every loop below is decreasing. *)
fun nat_of(x: int): [m:nat] int(m) = let
    val i = airlock_int(x)
in
    if i >= 0 then
        i
    else let
        val () = println!("event=jpg_decode status=rejected reason=negative_bound")
    in
        0
    end
end

(* Masked indices: the result is proven below its bound. *)
fun mask3(x: int): [k:nat | k < 4] int(k) = let
    val m = airlock_int(iand(x, 3))
in
    if m >= 0 then (if m < 4 then m else 0) else 0
end

fun mask6(x: int): [k:nat | k < 64] int(k) = let
    val m = airlock_int(iand(x, 63))
in
    if m >= 0 then (if m < 64 then m else 0) else 0
end

fun mask8(x: int): [k:nat | k < 256] int(k) = let
    val m = airlock_int(iand(x, 255))
in
    if m >= 0 then (if m < 256 then m else 0) else 0
end

fun mask9(x: int): [k:nat | k < 512] int(k) = let
    val m = airlock_int(iand(x, 511))
in
    if m >= 0 then (if m < 512 then m else 0) else 0
end
