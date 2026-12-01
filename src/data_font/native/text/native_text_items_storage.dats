#include "data_font/native/text/native_text_items_internal.hats"
staload "mem.sats"
#include "mem_array.hats"

(* The row count is the measured item count (at most the scalar count of the analysis); the
   rows are allocated for exactly that count, so every row index below it is proven. *)
fun allocated{n:nat}(a: !NativeTextAnalysis, n: int(n)): NativeItemsRead = let
    val empty: NativeTextItem = @{
        start = 0,
        finish = 0,
        sourceStart = 0,
        sourceEnd = 0,
        level = 0,
        script = @{code = SCRIPT_UNKNOWN}
    }
    val rows = mem_array_make_elt<NativeTextItem>(i2sz(n), empty)
    val items = NativeTextItems(rows, n)
    val filled = native_text_items_fill(a, items)
in
    if filled then
        NativeItemsAccepted(items)
    else let
        val () = native_text_items_dispose(items)
    in
        NativeItemsRejected(ItemsAdvance())
    end
end

implement native_text_items_make(a) = let
    val measured = native_text_items_measure(a)
in
    if measured.valid then
        allocated(a, measured.count)
    else
        NativeItemsRejected(ItemsAdvance())
end

implement native_text_items_count(items) = let
    val+ NativeTextItems(rows, n) = items
in
    n
end

implement native_text_items_at(items, index) = let
    val+ NativeTextItems(rows, n) = items
in
    arrayptr_get_at<NativeTextItem>(rows, i2sz(index))
end

implement native_text_items_set(items, index, item) = let
    val+ NativeTextItems(rows, n) = items
in
    arrayptr_set_at<NativeTextItem>(rows, i2sz(index), item)
end

(* One range check per request from outside: out of range is None, never a default row. *)
implement native_text_items_get(items, index) = let
    val+ NativeTextItems(rows, n) = items
    val k = airlock_int(index)
in
    if k >= 0 then (
        if k < n then
            Some_vt(arrayptr_get_at<NativeTextItem>(rows, i2sz(k)))
        else
            None_vt()
    ) else
        None_vt()
end

implement native_text_items_dispose(items) = let
    val+ ~NativeTextItems(rows, n) = items
in
    mem_array_free(rows, i2sz(n))
end
