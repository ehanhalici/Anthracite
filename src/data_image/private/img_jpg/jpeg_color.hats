#ifndef ANTHRACITE_JPEG_COLOR_HATS
#define ANTHRACITE_JPEG_COLOR_HATS

datatype JpegColorSpace =
  | JpegGray of () | JpegRGB of () | JpegYCbCr of ()
  | JpegCMYK of () | JpegYCCK of ()

fun jpeg_has_rgb_ids(meta: !Buf): bool =
  ieq(comp_get(meta, 0, COMP_ID), char2int0('R')) andalso
  ieq(comp_get(meta, 1, COMP_ID), char2int0('G')) andalso
  ieq(comp_get(meta, 2, COMP_ID), char2int0('B'))

fun jpeg_color_space(meta: !Buf): JpegColorSpace = let
  val count = buf_get32(meta, META_NCOMP)
  val adobe = buf_get32(meta, META_APP14)
  val jfif = buf_get32(meta, META_JFIF)
in
  if ieq(count, 1) then JpegGray()
  else if ieq(count, JPG_MAX_COMPONENTS) then
    (if ieq(adobe, JPG_ADOBE_CMYK_OR_RGB) then JpegCMYK()
     else if ieq(adobe, JPG_ADOBE_YCCK) then JpegYCCK() else JpegYCbCr())
  else if jpeg_has_rgb_ids(meta) orelse (ieq(adobe, JPG_ADOBE_CMYK_OR_RGB) andalso ieq(jfif, 0)) then JpegRGB()
  else JpegYCbCr()
end

(* One output pixel is the 4 bytes at o, proven by the row check in
   jpeg_render_row_bn. *)
fun jpeg_write_rgb{no:nat}{o:nat | o + 4 <= no}(out: !BufN(no), o: int(o), red: int, green: int, blue: int): void = let
  val () = bufn_set(out, o, red)
  val () = bufn_set(out, o + 1, green)
  val () = bufn_set(out, o + 2, blue)
  val () = bufn_set(out, o + 3, 255)
in () end

fun jpeg_ycck_pixel{no:nat}{o:nat | o + 4 <= no}(out: !BufN(no), o: int(o), y: int, cb: int, cr: int, black: int): void = let
  val c = ycbcr_rgb(y, cb, cr)
in
  jpeg_write_rgb(out, o, blinn_8x8(isub(255, c.r), black), blinn_8x8(isub(255, c.g), black), blinn_8x8(isub(255, c.b), black))
end

fun jpeg_color_pixel{no:nat}{o:nat | o + 4 <= no}(out: !BufN(no), o: int(o), p0: int, p1: int, p2: int, p3: int, color: JpegColorSpace): void =
  case+ color of
  | JpegGray() => jpeg_write_rgb(out, o, p0, p0, p0)
  | JpegRGB() => jpeg_write_rgb(out, o, p0, p1, p2)
  | JpegYCbCr() => let val c = ycbcr_rgb(p0, p1, p2) in jpeg_write_rgb(out, o, c.r, c.g, c.b) end
  | JpegCMYK() => jpeg_write_rgb(out, o, blinn_8x8(p0, p3), blinn_8x8(p1, p3), blinn_8x8(p2, p3))
  | JpegYCCK() => jpeg_ycck_pixel(out, o, p0, p1, p2, p3)

fun jpeg_render_columns{no,n0,n1,n2,n3:nat}{o,w:nat | o + 4*w <= no; w <= n0; w <= n1; w <= n2; w <= n3}{x:nat | x <= w} .<w-x>. (
  out: !BufN(no), o: int(o), plane0: !BufN(n0), plane1: !BufN(n1), plane2: !BufN(n2), plane3: !BufN(n3),
  w: int(w), color: JpegColorSpace, x: int(x)): void =
  if x >= w then ()
  else let
    val () = jpeg_color_pixel(out, o + 4*x, bufn_get(plane0, x), bufn_get(plane1, x), bufn_get(plane2, x), bufn_get(plane3, x), color)
  in
    jpeg_render_columns(out, o, plane0, plane1, plane2, plane3, w, color, x + 1)
  end

(* One row: width pixels at byte offset, from four line buffers of at least
   width bytes. Checked once per row; the line buffers are allocated width + 4
   bytes and the output holds width * height * 4 bytes, so a failing check is a
   contract violation (abort, as buf_set did). *)
fun jpeg_render_row_bn{no,n0,n1,n2,n3:nat}(
  out: !BufN(no), offset: int, plane0: !BufN(n0), plane1: !BufN(n1), plane2: !BufN(n2), plane3: !BufN(n3),
  width: int, color: JpegColorSpace): void = let
  val o = airlock_int(offset)
  val w = airlock_int(width)
in
  if o >= 0 then
    (if w >= 0 then
      (if o + 4*w <= bufn_capacity(out) then
        (if w <= bufn_capacity(plane0) then
          (if w <= bufn_capacity(plane1) then
            (if w <= bufn_capacity(plane2) then
              (if w <= bufn_capacity(plane3) then jpeg_render_columns(out, o, plane0, plane1, plane2, plane3, w, color, 0)
               else anth_die_void())
             else anth_die_void())
           else anth_die_void())
         else anth_die_void())
       else anth_die_void())
     else anth_die_void())
  else anth_die_void()
end

fun jpeg_render_color_row(out: &Buf >> _, offset: int, plane0: &Buf >> _, plane1: &Buf >> _, plane2: &Buf >> _, plane3: &Buf >> _, width: int, color: JpegColorSpace): void = let
  val () = buf_index_var(out)
  val () = buf_index_var(plane0)
  val () = buf_index_var(plane1)
  val () = buf_index_var(plane2)
  val () = buf_index_var(plane3)
  val () = jpeg_render_row_bn(out, offset, plane0, plane1, plane2, plane3, width, color)
  val () = buf_unindex_var(plane3)
  val () = buf_unindex_var(plane2)
  val () = buf_unindex_var(plane1)
  val () = buf_unindex_var(plane0)
in
  buf_unindex_var(out)
end

#endif
