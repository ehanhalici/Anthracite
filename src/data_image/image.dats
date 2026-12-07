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

datavtype Image_ =
    IMG of @{w = [w:nat] int(w), h = [h:nat] int(h), px = Buf, ok = Toggle}

assume Image = Image_

implement img_open() = IMG(@{w = 0, h = 0, px = buf_make(IMG_OPEN_BUFFER_INITIAL_BYTES), ok = Off})

implement img_free(im) = let
    val+ ~IMG(s) = im
in
    buf_free(s.px)
end

implement image_width(im) =
    case+ im of
    | @IMG(s) => let
            val v = s.w
        in
            fold@(im);
            v
        end

implement image_height(im) =
    case+ im of
    | @IMG(s) => let
            val v = s.h
        in
            fold@(im);
            v
        end

implement img_upload(im, r) =
    case+ im of
    | @IMG(s) => let
            val t =
                if is_off(s.ok) then
                    u_zero()
                else
                    rend_tex_buf(r, s.w, s.h, s.px)
        in
            fold@(im);
            t
        end

fun img_store(im: !Image, px: Buf, w: [w:nat] int(w), h: [h:nat] int(h)): void =
    case+ im of
    | @IMG(s) => let
            val old = s.px
            val () = s.px := px
            val () = s.w := w
            val () = s.h := h
            val () = s.ok := On
            val () = fold@(im)
            val () = buf_free(old)
        in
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

fun img_decode_typed(fmt: ImageFormat, src: !Buf, w: &int >> _, h: &int >> _): Buf =
    case+ fmt of
    | FormatPng() => decode_png(src, w, h)
    | FormatBmp() => decode_bmp(src, w, h)
    | FormatJpeg() => decode_jpg(src, w, h)
    | FormatUnknown() => buf_make(IMG_DECODE_TYPED_BUFFER_INITIAL_BYTES)

fun img_downscale_if_needed(im: !Image, w: int, h: int, path: string, f: string, l: int): void =
    if w > IMAGE_MAX_DIMENSION_PIXELS orelse h > IMAGE_MAX_DIMENSION_PIXELS then let
        val rw =
            if w >= h then
                IMAGE_MAX_DIMENSION_PIXELS
            else
                imax(1, idiv(imul(w, IMAGE_MAX_DIMENSION_PIXELS), h))
        val rh =
            if w >= h then
                imax(1, idiv(imul(h, IMAGE_MAX_DIMENSION_PIXELS), w))
            else
                IMAGE_MAX_DIMENSION_PIXELS
        val r = img_resize(im, rw, rh)
    in
        if ieq(r, 1) then
            ()
        else
            log_error_at(f, l, "IMAGE", "downscale failed", path)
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

fun img_decode_failed(px: Buf, path: string, f: string, l: int): [r:nat | r <= 1] int(r) = let
    val () = buf_free(px)
    val () = log_error_at(f, l, "IMAGE", "decode failed", path)
in
    0
end

fun img_apply_decoded(
    im: !Image,
    px: Buf,
    w: int,
    h: int,
    path: string,
    f: string,
    l: int
): [r:nat | r <= 1] int(r) = let
    val [w1:int] w1 = airlock_int(w)
    val [h1:int] h1 = airlock_int(h)
in
    if w1 > 0 then (
        if h1 > 0 then let
            val [n:int] n = airlock_int(imul(
                imul(w1, h1),
                4
            )) (* the size is tested against 0 before any index use *)
        in
            if n >= 0 then let
                var held: Buf = px
                val () =
                    if buf_len(held) < n then
                        buf_extend(held, n)
                    else
                        ()
                val () = img_store(im, held, w1, h1)
                val () = img_downscale_if_needed(im, w, h, path, f, l)
                val () = log_info_at(f, l, "IMAGE", "loaded successfully", path)
            in
                1
            end else let
                val () = buf_free(px)
                val () =
                    log_error_at(f, l, "IMAGE", "decode failed: pixel byte size overflow", path)
            in
                0
            end
        end else
            img_decode_failed(px, path, f, l)
    ) else
        img_decode_failed(px, path, f, l)
end

fun img_load_impl(
    im: !Image,
    path: string,
    input: TextFileResult,
    f: string,
    l: int
): [r:nat | r <= 1] int(r) =
    case+ img_bytes(input) of
    | ~None_vt() => let
            val () = log_error_at(f, l, "IMAGE", "file open/read failed", path)
        in
            0
        end
    | ~Some_vt(bytes) => let
            var raw: Buf = bytes
            val ty = img_detect_type(raw)
            var w: int = 0
            var h: int = 0
            val px = img_decode_typed(ty, raw, w, h)
            val () = buf_free(raw)
        in
            img_apply_decoded(im, px, w, h, path, f, l)
        end

implement img_load_at(im, path, input, file, line) = img_load_impl(im, path, input, file, line)

implement img_load(im, path, input) = img_load_impl(im, path, input, SOURCE_FILE, SOURCE_LINE)

fun resize_px_zero(dst: &Buf >> _): void = let
    val () = buf_push(dst, 0)
    val () = buf_push(dst, 0)
    val () = buf_push(dst, 0)
in
    buf_push(dst, 0)
end

(* One span check per pixel record: the 4 bytes at spos. A record outside the
   source reads as zero bytes, as buf_get_or_zero did. cap - sp is tested, not sp + 4, so the
   test itself cannot overflow: sp is then below the capacity, a size. *)
fun resize_px_bn{n:nat}(src: !BufN(n), dst: &Buf >> _, spos: int): void = let
    val sp = airlock_int(spos)
in
    if sp >= 0 then (
        if bufn_capacity(src) - sp >= 4 then let
            val () = buf_push(dst, bufn_get(src, sp))
            val () = buf_push(dst, bufn_get(src, sp + 1))
            val () = buf_push(dst, bufn_get(src, sp + 2))
        in
            buf_push(dst, bufn_get(src, sp + 3))
        end else
            resize_px_zero(dst)
    ) else
        resize_px_zero(dst)
end

fun resize_px_copy(src: &Buf >> _, dst: &Buf >> _, spos: int): void = let
    val () = buf_index_var(src)
    val () = resize_px_bn(src, dst, spos)
in
    buf_unindex_var(src)
end

(* Counts the pixels left in the row down to zero, so the step is a subtraction of two naturals
   (no bound on the size needed); the column is tw - left. *)
fun resize_row_loop{tw,left:nat | left <= tw} .<left>. (
    src: &Buf >> _,
    dst: &Buf >> _,
    sw: int,
    sh: int,
    tw: int(tw),
    th: int,
    ty: int,
    left: int(left)
): void =
    if left <= 0 then
        ()
    else let
        val tx = tw - left
        val sx = idiv(imul(tx, sw), tw)
        val sy = idiv(imul(ty, sh), th)
        val spos = imul(iadd(imul(sy, sw), sx), 4)
        val () = resize_px_copy(src, dst, spos)
    in
        resize_row_loop(src, dst, sw, sh, tw, th, ty, left - 1)
    end

(* The rows left down to zero; the row is th - left. *)
fun resize_rows_loop{tw,th,left:nat | left <= th} .<left>. (
    src: &Buf >> _,
    dst: &Buf >> _,
    sw: int,
    sh: int,
    tw: int(tw),
    th: int(th),
    left: int(left)
): void =
    if left <= 0 then
        ()
    else let
        val () = resize_row_loop(src, dst, sw, sh, tw, th, th - left, tw)
    in
        resize_rows_loop(src, dst, sw, sh, tw, th, left - 1)
    end

fun img_resize_apply{tw,th:nat}(
    im: !Image,
    in_w: int,
    in_h: int,
    tw: int(tw),
    th: int(th)
): [r:nat | r <= 1] int(r) = let
    val sz = imul(imul(tw, th), 4)
    var new_px = buf_make(iadd(sz, 16))
in
    case+ im of
    | @IMG(s) => let
            val () = resize_rows_loop(s.px, new_px, in_w, in_h, tw, th, th)
            val old_px = s.px
            val () = s.px := new_px
            val () = s.w := tw
            val () = s.h := th
            val () = fold@(im)
            val () = buf_free(old_px)
        in
            1
        end
end

(* The gate of the public sizes: a target below one pixel, or an empty image, resizes nothing. *)
implement img_resize(im, tw, th) =
    case+ im of
    | @IMG(s) => let
            val in_w = s.w
            val in_h = s.h
            val () = fold@(im)
            val w2 = airlock_int(tw)
            val h2 = airlock_int(th)
        in
            if w2 <= 0 then
                0
            else if h2 <= 0 then
                0
            else if in_w <= 0 then
                0
            else if in_h <= 0 then
                0
            else
                img_resize_apply(im, in_w, in_h, w2, h2)
        end

fun pix(im: !Image, i: int): int =
    case+ im of
    | @IMG(s) => let
            val v = buf_peek(s.px, i)
        in
            fold@(im);
            v
        end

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
            andalso ile(iabs(isub(jr, 40)), 30)
            andalso ile(iabs(isub(jg, 90)), 30)
            andalso ile(iabs(isub(jbl, 140)), 30)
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
