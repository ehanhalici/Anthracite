staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_items_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"

(* EGCs are indivisible. A cluster uses its leading scalar's resolved level;
   changes inside that cluster must not detach marks from their base. *)
fun native_text_items_make(a: !NativeTextAnalysis):<1> NativeItemsRead
fun native_text_items_count{n:nat}(items: !NativeTextItemsOf(n)):<> int(n)
fun native_text_items_at{n:nat}{i:nat | i < n}(
    items: !NativeTextItemsOf(n),
    index: int(i)
):<> NativeTextItem
(* A row index from outside the owner: parsed once against the count, None when out of range. *)
fun native_text_items_get{n:nat}(
    items: !NativeTextItemsOf(n),
    index: int
):<> Option_vt(NativeTextItem)
fun native_text_item_direction(item: NativeTextItem):<1> OtShapeDirection
fun native_text_items_dispose{n:nat}(items: NativeTextItemsOf(n)):<1> void
