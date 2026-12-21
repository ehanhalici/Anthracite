#ifndef ANTHRACITE_JPEG_COLOR_HATS
#define ANTHRACITE_JPEG_COLOR_HATS

datatype JpegColorSpace =
    | JpegGray of ()
    | JpegRGB of ()
    | JpegYCbCr of ()
    | JpegCMYK of ()
    | JpegYCCK of ()

fn jpeg_has_rgb_ids{gx,gy:jpg_mcu}{gb:jpg_pb}(hdr: &JpgHeader(gx, gy, gb)):<> bool =
    hdr.c0.id = char2int0('R') andalso hdr.c1.id = char2int0('G') andalso hdr.c2.id = char2int0('B')

fun jpeg_color_space{gx,gy:jpg_mcu}{gb:jpg_pb}(hdr: &JpgHeader(gx, gy, gb)):<1> JpegColorSpace = let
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
    ) else if jpeg_has_rgb_ids(hdr) orelse (ieq(adobe, JPG_ADOBE_CMYK_OR_RGB) andalso not(jfif))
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
    red: JpgByte,
    green: JpgByte,
    blue: JpgByte
):<!ntm,!wrt> void = let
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
):<!ntm,!wrt> void = let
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
):<!ntm,!wrt> void =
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
):<!ntm,!wrt> void =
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

(* One row: width pixels at byte offset o, from four line buffers of width + 4
   bytes; the caller proves that the row fits the output. *)
fun jpeg_render_row_bn
    {no:nat | no <= SZ_MAX}
    {w:int | 1 <= w; w <= JPG_SIDE_MAX}
    {o:nat | o + 4 * w <= no}
(
    out: !BufN(no),
    o: int(o),
    plane0: !BufN(w + 4),
    plane1: !BufN(w + 4),
    plane2: !BufN(w + 4),
    plane3: !BufN(w + 4),
    w: int(w),
    color: JpegColorSpace
):<!ntm,!wrt> void = jpeg_render_columns(out, o, plane0, plane1, plane2, plane3, w, color, 0)

#endif
