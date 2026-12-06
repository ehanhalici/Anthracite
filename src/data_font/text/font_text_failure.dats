#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"

fun failure_code(error: FontSpanFailure): int =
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

implement font_text_open(result) = let
    val (seal | read) = result
    prval FontTextSealed() = seal
in
    read
end

implement font_text_result_pixels(result) = let
    val read = font_text_open(result)
in
    case+ read.issue of
    | FontTextReady() => let
            val v = airlock_int(read.value)
        in
            (* Every producer of a pixel result derives it from a width that is never negative, so the logged branch is a defensive fallback only. *)
            if v >= 0 then
                v
            else let
                val () =
                    println!("event=native_text_dispatch status=rejected reason=negative_pixels")
            in
                0
            end
        end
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
