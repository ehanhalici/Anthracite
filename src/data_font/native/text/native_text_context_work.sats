staload "data_font/native/text/native_text_context_types.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_document.sats"
staload "data_text/unicode/unicode_property.sats"

(* The two passes fill the slots 0 .. scalar count: the slot count is the scalar count + 1 (k < n). *)
fun native_context_before{k:nat}{n:pos | k < n}(
    map: !PropertyMap(3),
    text: !ScalarTextOf(k),
    bidi: !BidiDocumentOf(k),
    contexts: !NativeTextContextsOf(n)
):<1> void
fun native_context_after{k:nat}{n:pos | k < n}(
    map: !PropertyMap(3),
    text: !ScalarTextOf(k),
    bidi: !BidiDocumentOf(k),
    contexts: !NativeTextContextsOf(n)
):<1> void
fun native_context_set_before{n,i:nat | i < n}(
    contexts: !NativeTextContextsOf(n),
    index: int(i),
    value: ArabicBoundary
):<!wrt> void
fun native_context_set_after{n,i:nat | i < n}(
    contexts: !NativeTextContextsOf(n),
    index: int(i),
    value: ArabicBoundary
):<!wrt> void
fun native_context_next(map: !PropertyMap(3), cp: int, current: ArabicBoundary):<1> ArabicBoundary
