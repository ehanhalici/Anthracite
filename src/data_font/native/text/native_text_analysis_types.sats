staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_document.sats"
staload "data_text/script/script_items_types.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/normalization/normalization_types.sats"

datatype NativeAnalysisFailure =
      AnalysisSpan
    | AnalysisNormalization
    | AnalysisScriptCapacity
    | AnalysisBidi
    | AnalysisBreaks

typedef NativeAnalysisError = @{
    reason = NativeAnalysisFailure,
    detail = int
}

(* n scalars; the grapheme column holds n+1 flags (one per boundary, start and end included), so every boundary
   index 0..n is a proven byte offset. *)
datavtype NativeTextAnalysisOf(n:int) =
    | {g:nat | 0 <= n; n + 1 <= g} NativeTextAnalysis of (
          ScalarTextOf(n),
          BidiDocumentOf(n),
          ScriptItems,
          LineBreakMapOf(n),
          BufN(g),
          int
      )

vtypedef NativeTextAnalysis = [n:nat] NativeTextAnalysisOf(n)

datavtype NativeAnalysisRead =
      NativeAnalysisAccepted of NativeTextAnalysis
    | NativeAnalysisRejected of NativeAnalysisError
