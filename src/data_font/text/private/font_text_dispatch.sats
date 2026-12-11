staload "foundation/pixel.sats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "core_render/render.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/text/span/font_span_types.sats"

(* A drawn span's status as a pixel result: a failed raster is logged (event=native_span_raster) and answered as a
   layout error. *)
fun font_text_raster_pixels{w:nat | w <= SPAN_PX_MAX}(
    s: FontRunStatus,
    width: int(w)
): FontTextPixels

(* A source copy for a draw or width request: a negative length, or a slice outside the buffer, is rejected
   (reported and answered as a failed request), never a clamped or empty source. *)
datavtype FontTextSource =
      FontTextSourceReady of Buf
    | FontTextSourceRejected of ()

(* The byte length of a raw text from outside, parsed once: usable means 0 <= size (a rejected length answers size 0). *)
typedef FontTextRawLength = [v:bool][m:int | ~v || m >= 0] @{
    usable = bool(v),
    size = int(m)
}

fun font_text_raw_length(n: int): FontTextRawLength
fun font_text_raw_source(p: ptr, length: int): FontTextSource
(* Raw text drawn or measured through the session's spare buffer (no copy buffer per call). *)
fun font_text_draw_raw{n:nat}(
    f: !Font,
    r: !Rend,
    p: ptr,
    length: int(n),
    x: int,
    y: int,
    color: uint
): FontTextPixels
fun font_text_width_raw{n:nat}(f: !Font, p: ptr, length: int(n)): FontTextPixels
fun font_text_slice_source(b: !Buf, start: int, length: int): FontTextSource
fun font_text_source_rejected(): int(0)
fun font_text_draw_baseline(
    f: !Font,
    r: !Rend,
    b: !Buf,
    length: int,
    x: double,
    baseline: double,
    color: uint
): FontTextPixels
fun font_text_scaled_buffer(
    f: !Font,
    r: !Rend,
    x: int,
    y: int,
    b: !Buf,
    n: int,
    color: uint,
    num: int,
    den: int
): PxNat
fun font_text_scaled_width{k:nat}{a,d:pos}(
    f: !Font,
    b: !Buf,
    n: int(k),
    num: int(a),
    den: int(d)
): PxNat
