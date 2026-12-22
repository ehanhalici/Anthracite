staload "foundation/arith.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_items_types.sats"

(* The end of the item that starts at start, a start below the scalar count: the end lies strictly past it, at most
   the scalar count. *)
fun native_text_item_finish_at{n,i:nat | i < n}(
    a: !NativeTextAnalysisOf(n),
    start: int(i)
):<1> [r:int | i < r; r <= n] int(r)
(* @(false, _) when start is not a scalar of the analysis or the range [start, finish) does not lie inside it. *)
fun native_text_item_read{s,f:nat | s <= f}(
    a: !NativeTextAnalysis,
    start: int(s),
    finish: int(f)
):<1> @(bool, NativeTextItem)
(* The item of a range proven inside the analysis: it starts at a scalar and ends past it. *)
fun native_text_item_read_at{n,s,f:nat | s < n; s <= f; f <= n}(
    a: !NativeTextAnalysisOf(n),
    start: int(s),
    finish: int(f)
):<1> NativeTextItem

(* The items of the analysis: every item ends strictly past its start, so the item count is at most the scalar
   count and the walk needs no advance test. *)
fun native_text_items_measure{n:nat}(
    a: !NativeTextAnalysisOf(n)
):<1> [c:nat | c <= n; c <= SZ_MAX] int(c)
fun native_text_items_fill{n,c:nat}(
    a: !NativeTextAnalysisOf(n),
    items: !NativeTextItemsOf(c)
):<1> bool
fun native_text_items_set{n:nat}{i:nat | i < n}(
    items: !NativeTextItemsOf(n),
    index: int(i),
    item: NativeTextItem
):<!wrt> void
