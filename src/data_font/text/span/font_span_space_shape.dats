#include "data_font/text/span/font_span_internal.hats"
staload "data_font/native/text/native_text_items_work.sats"

fun shaped(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    read: bool,
    item: NativeTextItem,
    options: FontSpanOptions
): FontNativeRead =
    if read then
        font_span_shape(f, assets, a, contexts, item, options)
    else
        FontNativeNoFace()

fun contextual(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    options: FontSpanOptions
): FontNativeRead =
    case+ native_text_context_make(assets, a) of
    | ~NativeContextRejected(error) => let
            val () = native_text_analysis_dispose(a)
        in
            FontNativeNoFace()
        end
    | ~NativeContextAccepted(contexts) => let
            val @(read, item) = native_text_item_read(a, 0, 1)
            val result = shaped(f, assets, a, contexts, read, item, options)
            val () = native_text_context_dispose(contexts)
            val () = native_text_analysis_dispose(a)
        in
            result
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
