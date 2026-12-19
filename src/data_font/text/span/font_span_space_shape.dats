#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/native/text/native_text_items_work.sats"

fn contextual(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    options: FontSpanOptions
):<1> FontNativeRead = let
    val contexts = native_text_context_make(assets, a)
    val @(read, item) = native_text_item_read(a, 0, 1)
in
    if read then let
        val result = font_span_shape(f, assets, a, contexts, item, options)
        val () = native_text_context_dispose(contexts)
        val () = native_text_analysis_dispose(a)
    in
        result
    end else let
        val () = native_text_context_dispose(contexts)
        val () = native_text_analysis_dispose(a)
    in
        FontNativeNoFace()
    end
end

implement font_span_space_shape(f, assets, options) = let
    val raw = bufn_make(1)
    val () = bufn_set(raw, 0, 32)
    val () = bufn_set_len(raw, 1)
    val b = buf_index_close(raw)
    val result = native_text_analyze(assets, b, 1, AutoLtr())
    val () = buf_free(b)
in
    case+ result of
    | ~NativeAnalysisRejected(error) => FontNativeNoFace()
    | ~NativeAnalysisAccepted(a) => contextual(f, assets, a, options)
end
