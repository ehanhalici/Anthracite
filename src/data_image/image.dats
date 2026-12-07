#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef IMG_OPEN_BUFFER_INITIAL_BYTES = 4
macdef IMG_DECODE_TYPED_BUFFER_INITIAL_BYTES = 4

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "data_text/source/text_source.sats"
staload "os/diag.sats"
staload "core_render/render.sats"
staload "data_image/image.sats"
staload "data_image/img_common.sats"
staload "data_image/img_png.sats"
staload "data_image/img_bmp.sats"
staload "data_image/img_jpg.sats"

macdef IMAGE_RGBA_CHANNELS = 4
macdef IMAGE_MAX_DIMENSION_PIXELS = 2048
macdef IMAGE_SIDE_MAX_VALUE = 8192
macdef IMAGE_SIGNATURE_PREFIX_BYTES = 4
macdef PNG_SIGNATURE_FIRST = 137
macdef PNG_SIGNATURE_P = 80
macdef PNG_SIGNATURE_N = 78
macdef PNG_SIGNATURE_G = 71
macdef BMP_SIGNATURE_B = 66
macdef BMP_SIGNATURE_M = 77
macdef JPEG_MARKER_PREFIX = 255
macdef JPEG_MARKER_START = 216

(* The format the signature names. *)
datatype ImageFormat =
    | FormatPng
    | FormatBmp
    | FormatJpeg
    | FormatUnknown

(* The pixels the loader holds: none yet, or an image of w x h pixels whose buffer has room for the
   w * h * 4 RGBA bytes. The size, the product and the capacity are one static fact, so reading a
   pixel of the image needs no test. *)
datavtype ImagePix =
    | PixNone
    | {w,h,a,m:nat |
          1 <= w;
          w <= IMAGE_SIDE_MAX;
          1 <= h;
          h <= IMAGE_SIDE_MAX;
          4 * a <= m;
          m <= SZ_MAX
      } PixSome of (MUL(h, w, a) | int(w), int(h), BufN(m))

datavtype Image_ =
    IMG of @{pix = ImagePix}

assume Image = Image_

fun pix_free(p: ImagePix): void =
    case+ p of
    | ~PixNone() => ()
    | ~PixSome(pf | w, h, b) => bufn_free(b)

fun pix_width(p: !ImagePix): [w:nat | w <= IMAGE_SIDE_MAX] int(w) =
    case+ p of
    | PixNone() => 0
    | @PixSome(pf | w, h, b) => let
            val v = w
        in
            fold@(p);
            v
        end

fun pix_height(p: !ImagePix): [h:nat | h <= IMAGE_SIDE_MAX] int(h) =
    case+ p of
    | PixNone() => 0
    | @PixSome(pf | w, h, b) => let
            val v = h
        in
            fold@(p);
            v
        end

(* 1 when the image holds pixels. *)
fun pix_present(p: !ImagePix): [r:nat | r <= 1] int(r) =
    case+ p of
    | PixNone() => 0
    | @PixSome(pf | w, h, b) => let
            prval () = fold@(p)
        in
            1
        end

implement img_open() = IMG(@{pix = PixNone()})

implement img_free(im) = let
    val+ ~IMG(s) = im
in
    pix_free(s.pix)
end

implement image_width(im) =
    case+ im of
    | @IMG(s) => let
            val v = pix_width(s.pix)
        in
            fold@(im);
            v
        end

implement image_height(im) =
    case+ im of
    | @IMG(s) => let
            val v = pix_height(s.pix)
        in
            fold@(im);
            v
        end

(* The texture of the pixels; none while the loader holds no image. *)
fun pix_upload(p: !ImagePix, r: !Rend): uint =
    case+ p of
    | PixNone() => u_zero()
    | @PixSome(pf | w, h, b) => let
            val t = rend_tex_rgba(r, w, h, bufn_ptr(b))
        in
            fold@(p);
            t
        end

implement img_upload(im, r) =
    case+ im of
    | @IMG(s) => let
            val t = pix_upload(s.pix, r)
        in
            fold@(im);
            t
        end

fun img_store(im: !Image, pix: ImagePix): void =
    case+ im of
    | @IMG(s) => let
            val old = s.pix
            val () = s.pix := pix
            val () = fold@(im)
        in
            pix_free(old)
        end

(* Signature bytes 0..3: the length is tested once, and a length of at least four is a
   capacity of at least four, so the four reads are proven. A shorter file is unknown. *)
fun img_detect_bn{n:nat}(src: !BufN(n)): ImageFormat =
    if bufn_len(src) < IMAGE_SIGNATURE_PREFIX_BYTES then
        FormatUnknown()
    else let
        val b0 = bufn_get(src, 0)
        val b1 = bufn_get(src, 1)
        val b2 = bufn_get(src, 2)
        val b3 = bufn_get(src, 3)
    in
        if b0 = PNG_SIGNATURE_FIRST
            andalso b1 = PNG_SIGNATURE_P
            andalso b2 = PNG_SIGNATURE_N
            andalso b3 = PNG_SIGNATURE_G
        then
            FormatPng()
        else if b0 = BMP_SIGNATURE_B andalso b1 = BMP_SIGNATURE_M then
            FormatBmp()
        else if b0 = JPEG_MARKER_PREFIX andalso b1 = JPEG_MARKER_START then
            FormatJpeg()
        else
            FormatUnknown()
    end

fun img_detect_type(src: &Buf >> _): ImageFormat = let
    val () = buf_index_var(src)
    val fmt = img_detect_bn(src)
    val () = buf_unindex_var(src)
in
    fmt
end

(* The JPEG gate: decode_jpg reports its size in two plain ints (its twin with a typed size comes
   with the JPEG slice), and this is the one place they are read back as a size. The decoder
   accepts at most IMAGE_SIDE_MAX pixels per side (JPG_MAX_DIM_PIXELS), so the tests below pass
   for every success it reports; a zero size is its rejection. *)
fun img_jpeg_gate(src: !Buf): Decoded = let
    var w: int = 0
    var h: int = 0
    val px = decode_jpg(src, w, h)
    val [w1:int] w1 = airlock_int(w)
    val [h1:int] h1 = airlock_int(h)
in
    if w1 < 1 then
        DecodedRejected(px)
    else if h1 < 1 then
        DecodedRejected(px)
    else if w1 > IMAGE_SIDE_MAX_VALUE then
        DecodedRejected(px)
    else if h1 > IMAGE_SIDE_MAX_VALUE then
        DecodedRejected(px)
    else
        DecodedPixels(w1, h1, px)
end

fun img_decode_typed(fmt: ImageFormat, src: !Buf): Decoded =
    case+ fmt of
    | FormatPng() => decode_png_sized(src)
    | FormatBmp() => decode_bmp_sized(src)
    | FormatJpeg() => img_jpeg_gate(src)
    | FormatUnknown() => DecodedRejected(buf_make(IMG_DECODE_TYPED_BUFFER_INITIAL_BYTES))

(* ---- resize ----
   A target pixel (x, y) of a tw x th image reads the source pixel (x * sw / tw, y * sh / th).
   The quotient of a numerator below the divisor times the scale is below the scale, so every
   source pixel lies in the w x h the buffer was sized for: no read leaves it. *)

(* q = x * sw / tw with x < tw is below sw: q * tw <= x * sw < tw * sw. *)
extern prfun scale_lt_lemma{tx,tw,sw,a,q,qy:int | 0 <= tx; tx < tw; 1 <= sw; 0 <= q; qy <= a}(
    pfa: MUL(tx, sw, a),
    pfq: MUL(q, tw, qy)
): [q < sw] void

primplement scale_lt_lemma{tx,tw,sw,a,q,qy}(pfa, pfq) =
    sif q >= sw then let
        prval pfu = mul_make{tw - tx,sw}()
        prval () = mul_pos_pos_pos(pfu)
        prval pft = mul_distribute2(pfa, pfu)
        prval pfs = mul_make{sw,tw}()
        prval () = mul_isfun(mul_commute(pft), pfs)
        prval pfv = mul_make{q - sw,tw}()
        prval () = mul_nat_nat_nat(pfv)
        prval pfqq = mul_distribute2(pfs, pfv)
        prval () = mul_isfun(pfq, pfqq)
    in
    end else
        ()

fun scale_lt{tx,tw,sw:int | 0 <= tx; tx < tw; 1 <= sw; tw <= IMAGE_SIDE_MAX; sw <= IMAGE_SIDE_MAX}(
    tx: int(tx),
    tw: int(tw),
    sw: int(sw)
): [q:nat | q < sw] int(q) = let
    val [c:int] (pfa | a) = arith_mul_bounded{IMAGE_SIDE_MAX,IMAGE_SIDE_MAX}(tx, sw)
    prval () = mul_nat_nat_nat(pfa)
    val q = arith_ndiv(a, tw)
    prval [q1:int,r1:int] pfd = divmod_istot{c,tw}()
    prval () = divmod_mul_elim(pfd)
    prval [qy:int] pfq = divmod_elim(pfd)
    prval () = scale_lt_lemma(pfa, pfq)
in
    q
end

(* A row of the product h * w that starts at rb = y * w, with y < h, ends within it. *)
extern prfun row_fit{h,w,a,y,rb:int | 0 <= y; y < h; 0 <= w}(
    pf: MUL(h, w, a),
    pfy: MUL(y, w, rb)
): [rb + w <= a] void

primplement row_fit{h,w,a,y,rb}(pf, pfy) = let
    prval pf1 = mul_add_const{1}(pfy)
    prval pfv = mul_make{h - (y + 1),w}()
    prval () = mul_nat_nat_nat(pfv)
    prval pfs = mul_distribute2(pf1, pfv)
    prval () = mul_isfun(pf, pfs)
in
end

(* The pixels x.. of one target row: the bytes at 4 * (dr + x) are the source bytes at
   4 * (sr + x * sw / tw). *)
fun resize_row
    {m,md,sw,tw,sr,dr:nat |
        1 <= sw;
        sw <= IMAGE_SIDE_MAX;
        1 <= tw;
        tw <= IMAGE_SIDE_MAX;
        m <= SZ_MAX;
        md <= SZ_MAX;
        4 * (sr + sw) <= m;
        4 * (dr + tw) <= md
    }
    {x:nat | x <= tw}
    .<tw-x>.
(
    src: !BufN(m),
    dst: !BufN(md),
    sw: int(sw),
    sr: int(sr),
    tw: int(tw),
    dr: int(dr),
    x: int(x)
): void =
    if x >= tw then
        ()
    else let
        val sx = scale_lt(x, tw, sw)
        val sp = 4 * (sr + sx)
        val dp = 4 * (dr + x)
        val () = bufn_set(dst, dp, bufn_get(src, sp))
        val () = bufn_set(dst, dp + 1, bufn_get(src, sp + 1))
        val () = bufn_set(dst, dp + 2, bufn_get(src, sp + 2))
        val () = bufn_set(dst, dp + 3, bufn_get(src, sp + 3))
    in
        resize_row(src, dst, sw, sr, tw, dr, x + 1)
    end

(* The rows y.. of the target: row y reads the source row y * sh / th. *)
fun resize_rows
    {m,md,sw,sh,sa,tw,th,da:nat |
        1 <= sw;
        sw <= IMAGE_SIDE_MAX;
        1 <= sh;
        sh <= IMAGE_SIDE_MAX;
        1 <= tw;
        tw <= IMAGE_SIDE_MAX;
        1 <= th;
        th <= IMAGE_SIDE_MAX;
        4 * sa <= m;
        4 * da <= md;
        m <= SZ_MAX;
        md <= SZ_MAX
    }
    {y:nat | y <= th}
    .<th-y>.
(
    pfs: MUL(sh, sw, sa), pfd: MUL(th, tw, da) | src: !BufN(m),
    dst: !BufN(md),
    sw: int(sw),
    sh: int(sh),
    tw: int(tw),
    th: int(th),
    y: int(y)
): void =
    if y >= th then
        ()
    else let
        val sy = scale_lt(y, th, sh)
        val [sr:int] (pfsr | sr) = arith_mul_bounded{IMAGE_SIDE_MAX,IMAGE_SIDE_MAX}(sy, sw)
        prval () = mul_nat_nat_nat(pfsr)
        prval () = row_fit(pfs, pfsr)
        val [dr:int] (pfdr | dr) = arith_mul_bounded{IMAGE_SIDE_MAX,IMAGE_SIDE_MAX}(y, tw)
        prval () = mul_nat_nat_nat(pfdr)
        prval () = row_fit(pfd, pfdr)
        val () = resize_row(src, dst, sw, sr, tw, dr, 0)
    in
        resize_rows(pfs, pfd | src, dst, sw, sh, tw, th, y + 1)
    end

(* The pixels resampled to tw x th; none stays none. The old buffer is released. *)
fun pix_resize{tw,th:pos | tw <= IMAGE_SIDE_MAX; th <= IMAGE_SIDE_MAX}(
    old: ImagePix,
    tw: int(tw),
    th: int(th)
): ImagePix =
    case+ old of
    | ~PixNone() => PixNone()
    | ~PixSome(pfs | sw, sh, src) => let
            val [da:int] (pfd | area) = arith_mul_bounded{IMAGE_SIDE_MAX,IMAGE_SIDE_MAX}(th, tw)
            prval () = mul_pos_pos_pos(pfd)
            val bytes = 4 * area
            val dst = bufn_make(bytes + 16)
            val () = resize_rows(pfs, pfd | src, dst, sw, sh, tw, th, 0)
            val () = bufn_set_len(dst, bytes)
            val () = bufn_free(src)
        in
            PixSome(pfd | tw, th, dst)
        end

fun img_resize_to{tw,th:pos | tw <= IMAGE_SIDE_MAX; th <= IMAGE_SIDE_MAX}(
    im: !Image,
    tw: int(tw),
    th: int(th)
): void =
    case+ im of
    | @IMG(s) => let
            val old = s.pix
            val () = s.pix := pix_resize(old, tw, th)
        in
            fold@(im)
        end

(* The side an image above IMAGE_MAX_DIMENSION_PIXELS is scaled down to, the other side keeping
   the proportion (at least one pixel). The longer side is the one above the limit. *)
fun img_downscale_if_needed{w,h:pos | w <= IMAGE_SIDE_MAX; h <= IMAGE_SIDE_MAX}(
    im: !Image,
    w: int(w),
    h: int(h)
): void =
    if w >= h then (
        if w > IMAGE_MAX_DIMENSION_PIXELS then let
            val q = scale_lt(IMAGE_MAX_DIMENSION_PIXELS, w, h)
            val rh = (if q < 1 then 1 else q): [r:pos | r <= IMAGE_SIDE_MAX] int(r)
        in
            img_resize_to(im, IMAGE_MAX_DIMENSION_PIXELS, rh)
        end else
            ()
    ) else if h > IMAGE_MAX_DIMENSION_PIXELS then let
        val q = scale_lt(IMAGE_MAX_DIMENSION_PIXELS, h, w)
        val rw = (if q < 1 then 1 else q): [r:pos | r <= IMAGE_SIDE_MAX] int(r)
    in
        img_resize_to(im, rw, IMAGE_MAX_DIMENSION_PIXELS)
    end else
        ()

(* The file's bytes when the reader delivered a non-empty file within the image limit. *)
fun img_bytes(input: TextFileResult): Option_vt(Buf) =
    case+ input of
    | ~TextFileError(code) => None_vt()
    | ~TextFile(b) => let
            val n = buf_len(b)
        in
            if n <= 0 orelse n > IMAGE_MAX_FILE_BYTES then let
                val () = buf_free(b)
            in
                None_vt()
            end else
                Some_vt(b)
        end

(* The decoded pixels as the stored kind: the buffer holds w * h * 4 bytes (a decoder that left
   it shorter is extended, as before) and has room for them, which the type records. *)
fun img_pix_of{w,h:pos | w <= IMAGE_SIDE_MAX; h <= IMAGE_SIDE_MAX}(
    w: int(w),
    h: int(h),
    px: Buf
): ImagePix = let
    val (pf | area) = arith_mul_bounded{IMAGE_SIDE_MAX,IMAGE_SIDE_MAX}(h, w)
    prval () = mul_pos_pos_pos(pf)
    val bytes = 4 * area
    var held: Buf = px
    val () =
        if buf_len(held) < bytes then
            buf_extend(held, bytes)
        else
            ()
    val () = buf_index_var(held)
    val () = bufn_reserve(held, bytes)
in
    PixSome(pf | w, h, held)
end

(* Why a load stored nothing; the text is the one logged for it. *)
datatype ImageFault =
    | FaultRead
    | FaultDecode

datavtype ImageOutcome =
    | OutcomeStored
    | OutcomeFailed of ImageFault

fun img_fault_text(why: ImageFault): string =
    case+ why of
    | FaultRead() => "file open/read failed"
    | FaultDecode() => "decode failed"

fun img_apply_decoded(im: !Image, dec: Decoded): ImageOutcome =
    case+ dec of
    | ~DecodedRejected(px) => let
            val () = buf_free(px)
        in
            OutcomeFailed(FaultDecode())
        end
    | ~DecodedPixels(w, h, px) => let
            val () = img_store(im, img_pix_of(w, h, px))
            val () = img_downscale_if_needed(im, w, h)
        in
            OutcomeStored()
        end

(* The load without its log line: what was stored, or why nothing was. *)
fun img_load_outcome(im: !Image, input: TextFileResult): ImageOutcome =
    case+ img_bytes(input) of
    | ~None_vt() => OutcomeFailed(FaultRead())
    | ~Some_vt(bytes) => let
            var raw: Buf = bytes
            val ty = img_detect_type(raw)
            val dec = img_decode_typed(ty, raw)
            val () = buf_free(raw)
        in
            img_apply_decoded(im, dec)
        end

(* The one place a load is logged. *)
fun img_report(outcome: ImageOutcome, path: string, f: string, l: int): [r:nat | r <= 1] int(r) =
    case+ outcome of
    | ~OutcomeStored() => let
            val () = log_info_at(f, l, "IMAGE", "loaded successfully", path)
        in
            1
        end
    | ~OutcomeFailed(why) => let
            val () = log_error_at(f, l, "IMAGE", img_fault_text(why), path)
        in
            0
        end

fun img_load_impl(
    im: !Image,
    path: string,
    input: TextFileResult,
    f: string,
    l: int
): [r:nat | r <= 1] int(r) = img_report(img_load_outcome(im, input), path, f, l)

implement img_load_at(im, path, input, file, line) = img_load_impl(im, path, input, file, line)

implement img_load(im, path, input) = img_load_impl(im, path, input, SOURCE_FILE, SOURCE_LINE)

(* 1 when the loader holds an image. *)
fun img_present(im: !Image): [r:nat | r <= 1] int(r) =
    case+ im of
    | @IMG(s) => let
            val r = pix_present(s.pix)
        in
            fold@(im);
            r
        end

(* The gate of the public sizes: a target below one pixel or above IMAGE_SIDE_MAX, or an empty
   image, resizes nothing. *)
implement img_resize(im, tw, th) = let
    val [w2:int] w2 = airlock_int(tw)
    val [h2:int] h2 = airlock_int(th)
in
    if w2 < 1 then
        0
    else if h2 < 1 then
        0
    else if w2 > IMAGE_SIDE_MAX_VALUE then
        0
    else if h2 > IMAGE_SIDE_MAX_VALUE then
        0
    else let
        val r = img_present(im)
        val () = img_resize_to(im, w2, h2)
    in
        r
    end
end

(* The byte at i of the stored pixels, or ~1 outside them. *)
fun pix_byte_of{i:nat}(p: !ImagePix, i: int(i)): [v:int | ~1 <= v; v < 256] int(v) =
    case+ p of
    | PixNone() => ~1
    | @PixSome(pf | w, h, b) => let
            val v = (if i < bufn_len(b) then bufn_get(b, i) else ~1): [v:int |
                ~1 <= v;
                v < 256
            ] int(v)
        in
            fold@(p);
            v
        end

fun pix{i:nat}(im: !Image, i: int(i)): [v:int | ~1 <= v; v < 256] int(v) =
    case+ im of
    | @IMG(s) => let
            val v = pix_byte_of(s.pix, i)
        in
            fold@(im);
            v
        end

(* v within 30 of the expected sample t. *)
fun near{v:int | ~1 <= v; v < 256}{t:nat | t < 256}(v: int(v), t: int(t)): bool =
    v - t <= 30 andalso t - v <= 30

(* The decoders run on bytes built in memory: a missing file reaches img_load as the reader's error. *)
fun selftest_png_ok(im: !Image): int = let
    val pn = img_load(im, "selftest.png", TextFile(make_png()))
    val pr = pix(im, 0)
    val pg = pix(im, 1)
    val pb2 = pix(im, 2)
    val bad = img_load(im, "nonexistent.png", TextFileError(~1))
in
    (
        if ieq(pn, 1)
            andalso ieq(bad, 0)
            andalso ieq(pr, 10)
            andalso ieq(pg, 20)
            andalso ieq(pb2, 30)
        then
            1
        else
            0
    )
end

fun selftest_bmp_ok(im: !Image): int = let
    val bn = img_load(im, "selftest.bmp", TextFile(make_bmp()))
    val br = pix(im, 0)
    val bg = pix(im, 1)
    val bb2 = pix(im, 2)
in
    (
        if ieq(bn, 1)
            andalso ieq(image_width(im), 2)
            andalso ieq(image_height(im), 1)
            andalso ieq(br, 10)
            andalso ieq(bg, 20)
            andalso ieq(bb2, 30)
        then
            1
        else
            0
    )
end

fun selftest_jpg_ok(im: !Image, pok: int, bok: int): int = let
    val jn = img_load(im, "selftest.jpg", TextFile(make_jpg()))
    val jr = pix(im, 0)
    val jg = pix(im, 1)
    val jbl = pix(im, 2)
    val jok = (
        if ieq(jn, 1)
            andalso ieq(image_width(im), 8)
            andalso ieq(image_height(im), 8)
            andalso near(jr, 40)
            andalso near(jg, 90)
            andalso near(jbl, 140)
        then
            1
        else
            0
    ): int
    val rok = img_resize(im, 4, 4)
    val r_w = image_width(im)
    val r_h = image_height(im)
    val resize_ok = (
        if ieq(rok, 1) andalso ieq(r_w, 4) andalso ieq(r_h, 4) then
            1
        else
            0
    ): int
    val () = println!(
        "png=",
        pok,
        " bmp=",
        bok,
        " jpg=",
        jok,
        " resize=",
        resize_ok,
        " r=",
        jr,
        " g=",
        jg,
        " b=",
        jbl
    )
in
    if ieq(jok, 1) andalso ieq(resize_ok, 1) then
        1
    else
        0
end

implement img_selftest() = let
    val im = img_open()
    val pok = selftest_png_ok(im)
    val bok = selftest_bmp_ok(im)
    val jok = selftest_jpg_ok(im, pok, bok)
    val () = img_free(im)
in
    (
        if ieq(pok, 1) andalso ieq(bok, 1) andalso ieq(jok, 1) then
            1
        else
            0
    )
end
