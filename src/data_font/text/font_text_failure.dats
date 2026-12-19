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

fn raster_status_code(s: FontRunStatus):<> int =
    case+ s of
    | FontRunReady() => 0
    | FontRunFace() => 1
    | FontRunScale() => 2
    | FontRunOverflow() => 3
    | FontRunRaster() => 4
    | FontRunGraph() => 5

implement font_text_valued(value) =
    (FontTextSealed() | @{issue = FontTextReady(), value = value, error = SpanShaping()})

implement font_text_unready() =
    (FontTextSealed() | @{issue = FontTextInactive(), value = 0, error = SpanShaping()})

implement font_text_layout_error(error) =
    (FontTextSealed() | @{issue = FontTextFailed(), value = 0, error = error})

implement font_text_raster_pixels(s, width) = let
    val code = raster_status_code(s)
    val () =
        if ine(code, 0) then
            println!("event=native_span_raster reason_code=", code)
        else
            ()
in
    case+ s of
    | FontRunReady() => font_text_valued(width)
    | FontRunFace() => font_text_layout_error(SpanShaping())
    | FontRunScale() => font_text_layout_error(SpanShaping())
    | FontRunOverflow() => font_text_layout_error(SpanOverflow())
    | FontRunRaster() => font_text_layout_error(SpanShaping())
    | FontRunGraph() => font_text_layout_error(SpanShaping())
end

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
