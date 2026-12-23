#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "foundation/work_tally.sats"
staload "data_font/text/private/font_text_dispatch.sats"

implement font_text_valued(value) =
    (FontTextSealed() | @{issue = FontTextReady(), value = value, error = SpanShaping()})

implement font_text_unready() =
    (FontTextSealed() | @{issue = FontTextInactive(), value = 0, error = SpanShaping()})

implement font_text_layout_error(error) =
    (FontTextSealed() | @{issue = FontTextFailed(), value = 0, error = error})

(* A raster failure is reported with its reason code, then answered as the layout error it stands for. *)
fn raster_failed(
    f: !Font,
    code: [k:pos | k <= 5] int(k),
    error: FontSpanFailure
):<1> FontTextResultOf(0) = let
    val () = font_report(f, ReportFont(ReportSpanRaster(code)))
in
    font_text_layout_error(error)
end

implement font_text_raster_pixels(f, s, width) =
    case+ s of
    | FontRunReady() => font_text_valued(width)
    | FontRunFace() => raster_failed(f, 1, SpanShaping())
    | FontRunScale() => raster_failed(f, 2, SpanShaping())
    | FontRunOverflow() => raster_failed(f, 3, SpanOverflow())
    | FontRunRaster() => raster_failed(f, 4, SpanShaping())
    | FontRunGraph() => raster_failed(f, 5, SpanShaping())

implement font_text_open(result) = let
    val (seal | read) = result
    prval FontTextSealed() = seal
in
    read
end

implement font_text_open_pixels(result) = let
    val (seal | read) = result
    prval FontTextSealed() = seal
in
    read
end

(* A failed layout is reported with its detail code, then answered as 0 pixels. *)
fn layout_failed(f: !Font, detail: [k:pos | k <= 9] int(k)):<1> int(0) = let
    val () = font_report(f, ReportFont(ReportTextLayout(detail)))
in
    0
end

fn layout_failure(f: !Font, error: FontSpanFailure):<1> int(0) =
    case+ error of
    | SpanAnalysis() => layout_failed(f, 1)
    | SpanItems() => layout_failed(f, 2)
    | SpanContext() => layout_failed(f, 3)
    | SpanShaping() => layout_failed(f, 4)
    | SpanCapacity() => layout_failed(f, 5)
    | SpanOverflow() => layout_failed(f, 6)
    | SpanParagraph() => layout_failed(f, 7)
    | SpanMissing() => layout_failed(f, 8)
    | SpanUnsupported() => layout_failed(f, 9)

implement font_text_result_pixels(f, result) = let
    val read = font_text_open_pixels(result)
in
    case+ read.issue of
    | FontTextReady() => read.value
    | FontTextInactive() => let
            val () = font_report(f, ReportFont(ReportTextInactive()))
        in
            0
        end
    | FontTextFailed() => layout_failure(f, read.error)
end
