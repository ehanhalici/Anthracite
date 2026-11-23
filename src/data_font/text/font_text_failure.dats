#include "data_font/private/font_text_internal.hats"
staload "data_font/text/private/font_text_dispatch.sats"
fun failure_code(error: FontSpanFailure): int = case+ error of
  | SpanAnalysis() => 1 | SpanItems() => 2 | SpanContext() => 3 | SpanShaping() => 4
  | SpanCapacity() => 5 | SpanOverflow() => 6 | SpanParagraph() => 7
  | SpanMissing() => 8 | SpanUnsupported() => 9
implement font_text_result_pixels(result) = case+ result of
  | ~FontTextValue(value) => let val v=airlock_int(value) in
    (* Every producer of a pixel result derives it from a width that is never negative, so the logged branch is a defensive fallback only. *)
    if v >= 0 then v else let val ()=println!("event=native_text_dispatch status=rejected reason=negative_pixels") in 0 end end
  | ~FontTextInactive() => let val ()=println!("event=native_text_dispatch reason=inactive") in 0 end
  | ~FontTextFailed(error) => let val ()=println!("event=native_text_dispatch reason=layout detail=",failure_code(error))
    in 0 end
