staload "foundation/arith.sats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_document.sats"
staload "data_text/script/script_items_types.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/normalization/normalization_types.sats"

datatype NativeAnalysisFailure =
      AnalysisSpan
    (* a scalar of a window starts or ends before the window's first scalar *)
    | AnalysisOffsets
    | AnalysisNormalization
    | AnalysisScriptCapacity
    | AnalysisBidi
    | AnalysisBreaks

(* Where a row starts or ends from the start of its paragraph: the difference of two source offsets, so
   it is negative for a row that does not belong to the paragraph. *)
typedef ParagraphOffset = [d:int | ~SZ_MAX <= d; d <= SZ_MAX] int(d)

(* The byte or scalar count of a refused text, or where a refused window starts. *)
typedef NativeAnalysisError = @{
    reason = NativeAnalysisFailure,
    detail = [d:int | ~SZ_MAX <= d] int(d)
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
          Nat
      )

vtypedef NativeTextAnalysis = [n:nat] NativeTextAnalysisOf(n)

datavtype NativeAnalysisRead =
      NativeAnalysisAccepted of NativeTextAnalysis
    | NativeAnalysisRejected of NativeAnalysisError
