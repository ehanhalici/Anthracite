#include "./../../../support/test_compare.hats"
staload "data_text/bidi/bidi_line.sats"
#include "text/bidi/bidi_probe.hats"

fun window_order{n,t,u:nat} .<n>. (
    left: int(n),
    whole: !BidiOrderOf(t),
    window: !BidiOrderOf(u),
    first: int,
    index: int
): bool =
    if left = 0 then
        true
    else
        ieq(probe_order(whole, index), first + probe_order(window, index))
            andalso window_order(left - 1, whole, window, first, index + 1)

fun window_levels{n,p,w:nat}{f,i:int} .<n>. (
    left: int(n),
    parent: !NativeTextAnalysisOf(p),
    window: !NativeTextAnalysisOf(w),
    first: int(f),
    index: int(i)
): bool =
    if left = 0 then
        true
    else let
        val script = probe_analysis_script(parent, first + index)
        val window_script = probe_analysis_script(window, index)
    in
        ieq(script.code, window_script.code)
            andalso ieq(
                probe_analysis_level(parent, first + index),
                probe_analysis_level(window, index)
            )
            andalso window_levels(left - 1, parent, window, first, index + 1)
    end

fun window_levels_checked{p,w:nat}{f:int}(
    count: int,
    parent: !NativeTextAnalysisOf(p),
    window: !NativeTextAnalysisOf(w),
    first: int(f)
): bool = let
    val n = airlock_int(count)
in
    if n >= 0 then
        window_levels(n, parent, window, first, 0)
    else
        false
end

fun window_orders_of{t,u:nat}(
    whole_order: !BidiOrderOf(t),
    local_order: !BidiOrderOf(u),
    first: int,
    count: int
): bool =
    ieq(bidi_order_count(whole_order), bidi_order_count(local_order))
        andalso (let
            val n = airlock_int(count)
        in
            if n >= 0 then
                window_order(n, whole_order, local_order, first, 0)
            else
                false
        end)

fun window_orders_local{t,k:nat}(
    whole_order: !BidiOrderOf(t),
    bidi: !BidiDocumentOf(k),
    text: !ScalarTextOf(k),
    map: !PropertyMap(2),
    first: int,
    count: int
): bool =
    case+ bidi_document_line(bidi, map, text, 0, airlock_int(count)) of
    | ~LineRejected() => false
    | ~LineOrdered(local_order) => let
            val ok = window_orders_of(whole_order, local_order, first, count)
            val () = bidi_order_dispose(local_order)
        in
            ok
        end

fun window_orders{a,b:nat}(
    old_bidi: !BidiDocumentOf(a),
    old: !ScalarTextOf(a),
    bidi: !BidiDocumentOf(b),
    text: !ScalarTextOf(b),
    map: !PropertyMap(2),
    first: int,
    count: int
): bool =
    case+ bidi_document_line(old_bidi, map, old, airlock_int(first), airlock_int(first + count)) of
    | ~LineRejected() => false
    | ~LineOrdered(whole_order) => let
            val ok = window_orders_local(whole_order, bidi, text, map, first, count)
            val () = bidi_order_dispose(whole_order)
        in
            ok
        end

fun window_examined{f:int}(
    assets: !NativeTextAssets,
    parent: !NativeTextAnalysis,
    window: NativeTextAnalysis,
    first: int(f),
    base: int,
    length: int
): int = let
    val+ NativeTextAssets(aux, words, lines, east) = assets
    val+ NativeTextAux(data, s, map, br, mirrors) = aux
    val+ NativeTextAnalysis(old, old_bidi, os, ob, og, old_length) = parent
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = window
    val count = scalar_count(text)
    val inherited = window_levels_checked(count, parent, window, first)
    val order = window_orders(old_bidi, old, bidi, text, map, first, count)
    val correct =
        ieq(source_length, length)
            andalso inherited
            andalso order
            andalso (ieq(count, 0) orelse ieq(probe_doc_base(bidi, 0), base))
    val () = native_text_analysis_dispose(window)
in
    if correct then 0 else 1
end

fun window_accept{f:int}(
    assets: !NativeTextAssets,
    text: string,
    start: ParagraphOffset,
    finish: ParagraphOffset,
    first: int(f),
    base: int
): int = let
    val source = bytes(text)
    val length = buf_len(source)
    val errors =
        case+ native_text_analyze(assets, source, length, AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(parent) => let
                val errors =
                    case+ native_text_analysis_window(parent, start, finish) of
                    | ~NativeAnalysisRejected(e) => 1
                    | ~NativeAnalysisAccepted(window) =>
                        window_examined(assets, parent, window, first, base, finish - start)
                val () = native_text_analysis_dispose(parent)
            in
                errors
            end
    val () = buf_free(source)
in
    errors
end

fun window_reject(
    parent: !NativeTextAnalysis,
    start: ParagraphOffset,
    finish: ParagraphOffset
): int =
    case+ native_text_analysis_window(parent, start, finish) of
    | ~NativeAnalysisRejected(e) => 0
    | ~NativeAnalysisAccepted(window) => let
            val () = native_text_analysis_dispose(window)
        in
            1
        end

fun window_invalid_cases(assets: !NativeTextAssets): int = let
    val source = bytes("a\314\225\314\200")
    val errors =
        case+ native_text_analyze(assets, source, 5, AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(parent) => let
                val rejected =
                    window_reject(parent, 0, 1)
                        + window_reject(parent, 1, 5)
                        + window_reject(parent, ~1, 5)
                        + window_reject(parent, 0, 6)
                        + window_reject(parent, 5, 0)
                val () = native_text_analysis_dispose(parent)
            in
                rejected
            end
    val () = buf_free(source)
in
    errors
end

(* A parent whose third scalar claims the source start of the first: a window that starts at the second
   refuses it (AnalysisOffsets) instead of placing it. *)
fun window_offsets_case(assets: !NativeTextAssets): int = let
    val source = bytes("abc")
    val errors =
        case+ native_text_analyze(assets, source, 3, AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(parent) => let
                val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) =
                    parent
                val whole = scalar_count(text) = 3
                val () =
                    if whole then
                        scalar_put_at(text, 2, 99, 0, 3)
                    else
                        ()
                val refused =
                    case+ native_text_analysis_window(parent, 1, 3) of
                    | ~NativeAnalysisRejected(e) => (
                            case+ e.reason of
                            | AnalysisOffsets() => true
                            | AnalysisSpan() => false
                            | AnalysisNormalization() => false
                            | AnalysisScriptCapacity() => false
                            | AnalysisBidi() => false
                            | AnalysisBreaks() => false
                        )
                    | ~NativeAnalysisAccepted(window) => let
                            val () = native_text_analysis_dispose(window)
                        in
                            false
                        end
                val () = native_text_analysis_dispose(parent)
            in
                if whole andalso refused then 0 else 1
            end
    val () = buf_free(source)
in
    errors
end

fun window_reject_text(
    assets: !NativeTextAssets,
    text: string,
    start: ParagraphOffset,
    finish: ParagraphOffset
): int = let
    val source = bytes(text)
    val length = buf_len(source)
    val errors =
        case+ native_text_analyze(assets, source, length, AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(parent) => let
                val rejected = window_reject(parent, start, finish)
                val () = native_text_analysis_dispose(parent)
            in
                rejected
            end
    val () = buf_free(source)
in
    errors
end

fun native_analysis_window_cases(assets: !NativeTextAssets): int =
    window_accept(assets, "بب 123 (abc) بب", 5, 8, 3, 1)
        + window_accept(assets, "a \342\200\253123 xyz\342\200\254 z", 5, 8, 3, 0)
        + window_accept(assets, "a \342\201\247ب 123 abc\342\201\251 z", 8, 12, 5, 0)
        + window_accept(assets, "بب 123 (abc) بب", 5, 14, 3, 1)
        + window_accept(assets, "a\314\225\314\200", 0, 5, 0, 0)
        + window_accept(assets, "I\314\207", 0, 3, 0, 0)
        + window_accept(assets, "a\nb", 0, 2, 0, 0)
        + window_accept(assets, "a\nb", 2, 3, 2, 0)
        + window_accept(assets, "\377A", 0, 1, 0, 0)
        + window_accept(assets, "", 0, 0, 0, 0)
        + window_reject_text(assets, "a\nb", 0, 3)
        + window_invalid_cases(assets)
        + window_offsets_case(assets)
