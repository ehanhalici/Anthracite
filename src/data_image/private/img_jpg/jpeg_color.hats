#ifndef ANTHRACITE_JPEG_COLOR_HATS
#define ANTHRACITE_JPEG_COLOR_HATS

datatype JpegColorSpace =
    | JpegGray of ()
    | JpegRGB of ()
    | JpegYCbCr of ()
    | JpegCMYK of ()
    | JpegYCCK of ()

fun jpeg_has_rgb_ids(hdr: &JpgHeader): bool =
    hdr.c0.id = char2int0('R') andalso hdr.c1.id = char2int0('G') andalso hdr.c2.id = char2int0('B')

fun jpeg_color_space(hdr: &JpgHeader): JpegColorSpace = let
    val count = hdr.ncomp
    val adobe = hdr.app14
    val jfif = hdr.jfif
in
    if count = 1 then
        JpegGray()
    else if count = JPG_MAX_COMPONENTS then (
        if ieq(adobe, JPG_ADOBE_CMYK_OR_RGB) then
            JpegCMYK()
        else if ieq(adobe, JPG_ADOBE_YCCK) then
            JpegYCCK()
        else
            JpegYCbCr()
    ) else if jpeg_has_rgb_ids(hdr) orelse (ieq(adobe, JPG_ADOBE_CMYK_OR_RGB) andalso ieq(jfif, 0))
    then
        JpegRGB()
    else
        JpegYCbCr()
end

(* One output pixel is the 4 bytes at o, proven by the row check in
   jpeg_render_row_bn. *)
fun jpeg_write_rgb{no:nat | no <= SZ_MAX}{o:nat | o + 4 <= no}(
    out: !BufN(no),
    o: int(o),
    red: int,
    green: int,
    blue: int
): void = let
    val () = bufn_set(out, o, red)
    val () = bufn_set(out, o + 1, green)
    val () = bufn_set(out, o + 2, blue)
    val () = bufn_set(out, o + 3, 255)
in
    ()
end

fun jpeg_ycck_pixel{no:nat | no <= SZ_MAX}{o:nat | o + 4 <= no}(
    out: !BufN(no),
    o: int(o),
    y: JpgByte,
    cb: JpgByte,
    cr: JpgByte,
    black: JpgByte
): void = let
    val c = ycbcr_rgb(y, cb, cr)
in
    jpeg_write_rgb(
        out,
        o,
        blinn_8x8(255 - c.r, black),
        blinn_8x8(255 - c.g, black),
        blinn_8x8(255 - c.b, black)
    )
end

fun jpeg_color_pixel{no:nat | no <= SZ_MAX}{o:nat | o + 4 <= no}(
    out: !BufN(no),
    o: int(o),
    p0: JpgByte,
    p1: JpgByte,
    p2: JpgByte,
    p3: JpgByte,
    color: JpegColorSpace
): void =
    case+ color of
    | JpegGray() => jpeg_write_rgb(out, o, p0, p0, p0)
    | JpegRGB() => jpeg_write_rgb(out, o, p0, p1, p2)
    | JpegYCbCr() => let
            val c = ycbcr_rgb(p0, p1, p2)
        in
            jpeg_write_rgb(out, o, c.r, c.g, c.b)
        end
    | JpegCMYK() => jpeg_write_rgb(out, o, blinn_8x8(p0, p3), blinn_8x8(p1, p3), blinn_8x8(p2, p3))
    | JpegYCCK() => jpeg_ycck_pixel(out, o, p0, p1, p2, p3)

fun jpeg_render_columns
    {no,n0,n1,n2,n3:nat | no <= SZ_MAX}
    {o,w:nat | o + 4 * w <= no; w <= n0; w <= n1; w <= n2; w <= n3}
    {x:nat | x <= w}
    .<w-x>.
(
    out: !BufN(no),
    o: int(o),
    plane0: !BufN(n0),
    plane1: !BufN(n1),
    plane2: !BufN(n2),
    plane3: !BufN(n3),
    w: int(w),
    color: JpegColorSpace,
    x: int(x)
): void =
    if x >= w then
        ()
    else let
        val () = jpeg_color_pixel(
            out,
            o + 4 * x,
            bufn_get(plane0, x),
            bufn_get(plane1, x),
            bufn_get(plane2, x),
            bufn_get(plane3, x),
            color
        )
    in
        jpeg_render_columns(out, o, plane0, plane1, plane2, plane3, w, color, x + 1)
    end

(* One row: width pixels at byte offset, from four line buffers of width + 4
   bytes. The output span is checked once per row (the output holds width *
   height * 4 bytes). False when it does not fit, which rejects the image. *)
fun jpeg_render_row_bn
    {no:nat}
    {w:int | 1 <= w; w <= JPG_SIDE_MAX}
    {o:nat | o <= 4 * JPG_SIDE_MAX * JPG_SIDE_MAX}
(
    out: !BufN(no),
    o: int(o),
    plane0: !BufN(w + 4),
    plane1: !BufN(w + 4),
    plane2: !BufN(w + 4),
    plane3: !BufN(w + 4),
    w: int(w),
    color: JpegColorSpace
): bool =
    if o + 4 * w > bufn_capacity(out) then
        false
    else let
        val () = jpeg_render_columns(out, o, plane0, plane1, plane2, plane3, w, color, 0)
    in
        true
    end

#endif
