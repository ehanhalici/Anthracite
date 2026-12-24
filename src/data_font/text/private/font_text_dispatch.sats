staload "foundation/pixel.sats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/text/span/font_span_types.sats"

(* A drawn span's status as a pixel result: a failed raster is reported (font_report) and answered as a
   layout error. *)
fun font_text_raster_pixels{w:nat | w <= SPAN_PX_MAX}(
    f: !Font,
    s: FontRunStatus,
    width: int(w)
):<1> FontTextPixels

(* A source copy for a draw or width request: a slice outside the buffer is rejected
   (reported and answered as a failed request), never a clamped or empty source. *)
datavtype FontTextSource =
      FontTextSourceReady of Buf
    | FontTextSourceRejected of ()

(* The byte length a slice is asked for with (font_draw_at), parsed once: usable means 0 <= size (a rejected length answers size 0). *)
typedef FontTextRawLength(n:int) = [v:bool][m:nat |
    (v && n >= 0 && m == n) || (~v && n < 0 && m == 0)
] @{
    usable = bool(v),
    size = int(m)
}

fun font_text_raw_length{n:int}(n: int(n)):<> FontTextRawLength(n)
(* Raw text drawn or measured through the session's spare buffer (no copy buffer per call). *)
fun font_text_draw_raw{n:nat}(
    f: !Font,
    r: !Rend,
    p: ptr,
    length: int(n),
    x: DrawPlace,
    y: DrawPlace,
    color: uint
):<1> FontTextPixels
fun font_text_width_raw{n:nat}(f: !Font, p: ptr, length: int(n)):<1> FontTextPixels
fun font_text_slice_source(b: !Buf, start: Nat, length: Nat):<1> FontTextSource
fun font_text_source_rejected(f: !Font):<!wrt> int(0)
fun font_text_draw_baseline(
    f: !Font,
    r: !Rend,
    b: !Buf,
    length: Nat,
    x: double,
    baseline: double,
    color: uint
):<1> FontTextPixels
fun font_text_scaled_buffer(
    f: !Font,
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    b: !Buf,
    n: Nat,
    color: uint,
    num: [k:pos] int(k),
    den: [k:pos] int(k)
):<1> PxNat
fun font_text_scaled_width{k:nat}{a,d:pos}(
    f: !Font,
    b: !Buf,
    n: int(k),
    num: int(a),
    den: int(d)
):<1> PxNat
