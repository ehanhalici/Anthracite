staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_items_types.sats"

(* The end of the item that starts at start: past start, at most the scalar count. ~1 (logged as rejected) only for a negative start, which no caller produces: every walk starts at 0 and advances. *)
fun native_text_item_finish{n:nat}(
    a: !NativeTextAnalysisOf(n),
    start: int
): [r:int | r >= ~1; r <= n] int(r)
(* @(false, _) when start is not a scalar of the analysis or the range [start, finish) does not lie inside it. *)
fun native_text_item_read(a: !NativeTextAnalysis, start: int, finish: int): @(bool, NativeTextItem)

(* An item that does not end past its start is a broken analysis: measure reports valid=false and fill returns false. *)
typedef NativeItemsMeasure = [c:nat] @{
    valid = bool,
    count = int(c)
}

fun native_text_items_measure(a: !NativeTextAnalysis): NativeItemsMeasure
fun native_text_items_fill{n:nat}(a: !NativeTextAnalysis, items: !NativeTextItemsOf(n)): bool
fun native_text_items_set{n:nat}{i:nat | i < n}(
    items: !NativeTextItemsOf(n),
    index: int(i),
    item: NativeTextItem
): void
