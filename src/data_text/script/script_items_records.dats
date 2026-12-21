#include "data_text/script/script_items_internal.hats"
#include "mem_array.hats"

implement script_items_charge(remaining, cost) = let
    val left = remaining
in
    if left < cost then
        false
    else let
        val () = remaining := left - cost
    in
        true
    end
end

implement script_items_wild(set) =
    case+ set.kind of
    | ScriptExplicitSet() => false
    | ScriptSingleton() => set.script.code = SCRIPT_COMMON orelse set.script.code = SCRIPT_INHERITED

implement script_items_initial(start) =
    @{start = start, count = 0, preferred = @{code = SCRIPT_COMMON}, depth = 0}

fun fill{l:addr}{m,n,i:nat | m <= SZ_MAX; i + n <= m} .<n>. (
    left: int(n),
    output: !arrayptr(ScriptValue, l, m),
    index: int(i),
    code: ScriptValue
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = arrayptr_set_at<ScriptValue>(output, g1int2uint_int_size(index), code)
    in
        fill(left - 1, output, index + 1, code)
    end

implement script_items_fill(w, start, finish, code) =
    case+ w of
    | @ScriptItemsWorkspace(output, bounds, stack, heads, candidates) => let
            val () = fill(finish - start, output, start, code.code)
        in
            fold@(w)
        end

implement script_items_count(items) = let
    val+ ScriptItems(b, n) = items
in
    n
end

implement script_items_blank(count) =
    ScriptItems(mem_array_make_elt<ScriptValue>(g1int2uint_int_size(count), 0), count)

implement script_items_put_at(items, index, code) = let
    val+ ScriptItems(b, n) = items
in
    arrayptr_set_at<ScriptValue>(b, g1int2uint_int_size(index), code.code)
end

(* The public contract: an index outside the stored codes reads as zero. *)
implement script_items_code_at(items, index) = let
    val+ ScriptItems(b, n) = items
in
    if index < 0 then
        @{code = 0}
    else if index >= n then
        @{code = 0}
    else
        @{code = arrayptr_get_at<ScriptValue>(b, g1int2uint_int_size(index))}
end

implement script_items_dispose(items) = let
    val+ ~ScriptItems(b, n) = items
in
    mem_array_free<ScriptValue>(b, g1int2uint_int_size(n))
end
