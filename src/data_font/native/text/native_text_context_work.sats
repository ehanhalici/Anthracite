staload "data_font/native/text/native_text_context_types.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_document.sats"
staload "data_text/unicode/unicode_property.sats"
(* The two passes fill the slots 0 .. scalar count; false when the slot count is not the scalar count + 1. *)
fun native_context_before{n:pos}(map: !PropertyMap(3),text: !ScalarText,bidi: !BidiDocument,contexts: !NativeTextContextsOf(n)): bool
fun native_context_after{n:pos}(map: !PropertyMap(3),text: !ScalarText,bidi: !BidiDocument,contexts: !NativeTextContextsOf(n)): bool
fun native_context_set_before{n,i:nat | i < n}(contexts: !NativeTextContextsOf(n),index: int(i),value: ArabicBoundary): void
fun native_context_set_after{n,i:nat | i < n}(contexts: !NativeTextContextsOf(n),index: int(i),value: ArabicBoundary): void
fun native_context_next(map: !PropertyMap(3),cp: int,current: ArabicBoundary): ArabicBoundary
