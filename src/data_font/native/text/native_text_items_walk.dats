#include "data_font/native/text/native_text_items_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* left scalars remain, so the next item starts at limit - left and ends strictly past it: the scalars left
   shrink by at least one per item, and the items counted so far never exceed the scalars consumed. *)
fun measure{n,k,c:nat | k <= n; c + k <= n; 4 * n <= SZ_MAX} .<k>. (
    left: int(k),
    a: !NativeTextAnalysisOf(n),
    limit: int(n),
    count: int(c)
):<1> [r:nat | r <= n] int(r) =
    if left = 0 then
        count
    else let
        val next = native_text_item_finish_at(a, limit - left)
    in
        measure(limit - next, a, limit, count + 1)
    end

(* A row at or past the allocated count is a broken measure: reported as false, never written. rows
   counts the rows still free, so the row written is items - rows. *)
fun fill{n,k,m,r:nat | k <= n; r <= m} .<k>. (
    left: int(k),
    a: !NativeTextAnalysisOf(n),
    limit: int(n),
    items: !NativeTextItemsOf(m),
    rows: int(r)
):<1> bool =
    if left = 0 then
        true
    else if rows = 0 then
        false
    else let
        val index = limit - left
        val finish = native_text_item_finish_at(a, index)
        val item = native_text_item_read_at(a, index, finish)
        val () = native_text_items_set(items, native_text_items_count(items) - rows, item)
    in
        fill(limit - finish, a, limit, items, rows - 1)
    end

implement native_text_items_measure(a) = let
    val limit = native_text_analysis_count(a)
in
    measure(limit, a, limit, 0)
end

implement native_text_items_fill(a, items) = let
    val limit = native_text_analysis_count(a)
in
    fill(limit, a, limit, items, native_text_items_count(items))
end
