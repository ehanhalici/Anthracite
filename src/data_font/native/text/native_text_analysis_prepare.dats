#include "data_font/private/native_text_analysis_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun analyzed(
    assets: !NativeTextAssets,
    text: ScalarText,
    direction: ParagraphDirection,
    source_length: int
): NativeAnalysisRead = let
    val+ NativeTextAssets(aux, words, lines, east) = assets
    val+ NativeTextAux(base, s, b, brackets, mirrors) = aux
    val+ NativeTextBase(shape, n, mcm) = base
    val+ NativeShapeData(db, c, i, j) = shape
in
    case+ script_items_make(s, db, b, text, brackets) of
    | ~ScriptItemsRejected(status) => let
            val () = scalar_dispose(text)
        in
            NativeAnalysisRejected(@{reason = AnalysisScriptCapacity(), detail = 0})
        end
    | ~ScriptItemsAccepted(items) => (
            case+ bidi_document_make(b, text, brackets, direction) of
            | ~DocumentRejected() => let
                    val () = script_items_dispose(items)
                    val () = scalar_dispose(text)
                in
                    NativeAnalysisRejected(@{reason = AnalysisBidi(), detail = 0})
                end
            | ~DocumentBuilt(bidi) => (
                    case+ line_boundaries(lines, east, c, db, text) of
                    | ~LineBoundariesRejected() => let
                            val () = bidi_document_dispose(bidi)
                            val () = script_items_dispose(items)
                            val () = scalar_dispose(text)
                        in
                            NativeAnalysisRejected(@{reason = AnalysisBreaks(), detail = 0})
                        end
                    | ~LineBoundariesMade(breaks) => let
                            val graphemes = grapheme_boundaries(db, text)
                        in
                            NativeAnalysisAccepted(NativeTextAnalysis(
                                text,
                                bidi,
                                items,
                                breaks,
                                graphemes,
                                source_length
                            ))
                        end
                )
        )
end

fun normalized(
    assets: !NativeTextAssets,
    text: ScalarText,
    direction: ParagraphDirection,
    source_length: int
): NativeAnalysisRead = let
    val+ NativeTextAssets(aux, words, lines, east) = assets
    val+ NativeTextAux(base, s, b, brackets, mirrors) = aux
    val+ NativeTextBase(shape, n, mcm) = base
    val result = normalization_apply(n, text, NFC())
    val () = scalar_dispose(text)
in
    case+ result of
    | ~CannotNormalize(e) =>
        NativeAnalysisRejected(@{reason = AnalysisNormalization(), detail = e.detail})
    | ~NormalizedText(view) => analyzed(assets, view, direction, source_length)
end

implement native_text_analyze(assets, source, length, direction) =
    case+ text_decode(source, length) of
    | ~InvalidTextSpan() => NativeAnalysisRejected(@{reason = AnalysisSpan(), detail = length})
    | ~DecodedText(text) => normalized(assets, text, direction, length)
