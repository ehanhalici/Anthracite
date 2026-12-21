staload "mem.sats"
staload "foundation/arith.sats"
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
):<1> FontSpanCandidate
fun font_span_candidate_same(first: FontSpanCandidate, second: FontSpanCandidate):<> bool
(* The cut table stores a nonzero code (1..7) at the start of every final item: the candidate of its first cluster, which is
   the candidate of the whole item. The decode reports false for a code outside 1..7 (the candidate is then a placeholder). *)
fun font_span_candidate_code(c: FontSpanCandidate):<> [k:pos | k <= 7] int(k)
fun font_span_candidate_of_code(code: natLt(256)):<> @(bool, FontSpanCandidate)
(* The end of the cluster that starts at start, inside a limit that lies inside the analysis: past the start and at most
   the limit (a boundary flag is looked up for every scalar between them, so a cluster never runs past the limit). *)
fun font_span_cluster_finish{n,s,L:nat | s < L; L <= n; n <= SZ_MAX}(
    a: !NativeTextAnalysisOf(n),
    start: int(s),
    limit: int(L)
):<1> [f:int | s < f; f <= L] int(f)
(* The cut table holds one byte per scalar (n <= c); every item and cluster ends past its start, so the
   walk always completes. *)
fun font_span_partition_mark{n,c:nat | n <= c; n <= SZ_MAX}(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(n),
    cuts: !BufN(c)
):<1> void

(* The items with, row for row, the face candidate their partition computed; an item is a run of scalars, so the count n
   is at most the scalar count and 4*n <= SZ_MAX. *)
datavtype FontSpanItemsRead =
      {n:nat | 4 * n <= SZ_MAX} FontSpanItemsAccepted of (
          NativeTextItemsOf(n),
          arrayptr(FontSpanCandidate, n)
      )
    | FontSpanItemsRejected of NativeItemsFailure

fun font_span_items_make{n:nat}(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(n)
):<1> FontSpanItemsRead
