staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_items_types.sats"
fun native_text_item_finish(a: !NativeTextAnalysis,start: int): int
fun native_text_item_read(a: !NativeTextAnalysis,start: int,finish: int): NativeTextItem
(* An item that does not end past its start is a broken analysis: measure reports valid=false and fill returns false. *)
typedef NativeItemsMeasure = @{valid=bool,count=int}
fun native_text_items_measure(a: !NativeTextAnalysis): NativeItemsMeasure
fun native_text_items_fill(a: !NativeTextAnalysis,items: !NativeTextItems): bool
fun native_text_items_set(items: !NativeTextItems,index: int,item: NativeTextItem): void
