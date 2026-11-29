staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_items_types.sats"

datatype FontSpanCandidate =
      SpanPrimaryCandidate
    | SpanFallbackCandidate
    | SpanSymbolCandidate
    | SpanEmojiCandidate
    | SpanMissingCandidate
    | SpanTabCandidate
    | SpanLineEndCandidate

fun font_span_candidate(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
): FontSpanCandidate
fun font_span_candidate_same(first: FontSpanCandidate, second: FontSpanCandidate): bool
(* The cut table stores a nonzero code (1..7) at the start of every final item: the candidate of its first cluster, which is
   the candidate of the whole item. The decode reports false for a code outside 1..7 (the candidate is then a placeholder). *)
fun font_span_candidate_code(c: FontSpanCandidate): int
fun font_span_candidate_of_code(code: int): @(bool, FontSpanCandidate)
fun font_span_cluster_finish(a: !NativeTextAnalysis, start: int, limit: int): int
fun font_span_partition_mark{c:nat}(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    cuts: !BufN(c)
): bool

(* The items with, row for row, the face candidate their partition computed. *)
datavtype FontSpanItemsRead =
      {n:nat} FontSpanItemsAccepted of (NativeTextItemsOf(n), arrayptr(FontSpanCandidate, n))
    | FontSpanItemsRejected of NativeItemsFailure

fun font_span_items_make(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis
): FontSpanItemsRead
