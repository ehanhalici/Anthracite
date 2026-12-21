staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_context_types.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"

(* Two linear passes cache the nearest non-transparent neighbour at each
   scalar boundary, without joining across Unicode paragraph boundaries. *)
fun native_text_context_make(
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis
):<1> NativeTextContexts
(* The boundary before start and after finish: compared once with the slot count; None when the range ends
   outside it. *)
fun native_text_context_at{n:pos}{s,f:nat | s <= f}(
    contexts: !NativeTextContextsOf(n),
    start: int(s),
    finish: int(f)
):<> Option_vt(ArabicContext)
fun native_text_context_dispose{n:pos}(contexts: NativeTextContextsOf(n)):<1> void
