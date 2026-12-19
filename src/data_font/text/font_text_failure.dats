#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"

fn failure_code(error: FontSpanFailure):<> int =
    case+ error of
    | SpanAnalysis() => 1
    | SpanItems() => 2
    | SpanContext() => 3
    | SpanShaping() => 4
    | SpanCapacity() => 5
    | SpanOverflow() => 6
    | SpanParagraph() => 7
    | SpanMissing() => 8
    | SpanUnsupported() => 9

implement font_text_valued(value) =
    (FontTextSealed() | @{issue = FontTextReady(), value = value, error = SpanShaping()})

implement font_text_unready() =
    (FontTextSealed() | @{issue = FontTextInactive(), value = 0, error = SpanShaping()})

implement font_text_layout_error(error) =
    (FontTextSealed() | @{issue = FontTextFailed(), value = 0, error = error})

(* A raster failure is logged with its reason code, then answered as the layout error it stands for. *)
fn raster_failed(code: int, error: FontSpanFailure):<1> FontTextResultOf(0) = let
    val () = println!("event=native_span_raster reason_code=", code)
in
    font_text_layout_error(error)
end

implement font_text_raster_pixels(s, width) =
    case+ s of
    | FontRunReady() => font_text_valued(width)
    | FontRunFace() => raster_failed(1, SpanShaping())
    | FontRunScale() => raster_failed(2, SpanShaping())
    | FontRunOverflow() => raster_failed(3, SpanOverflow())
    | FontRunRaster() => raster_failed(4, SpanShaping())
    | FontRunGraph() => raster_failed(5, SpanShaping())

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

implement font_text_result_pixels(result) = let
    val read = font_text_open_pixels(result)
in
    case+ read.issue of
    | FontTextReady() => read.value
    | FontTextInactive() => let
            val () = println!("event=native_text_dispatch reason=inactive")
        in
            0
        end
    | FontTextFailed() => let
            val () = println!(
                "event=native_text_dispatch reason=layout detail=",
                failure_code(read.error)
            )
        in
            0
        end
end
