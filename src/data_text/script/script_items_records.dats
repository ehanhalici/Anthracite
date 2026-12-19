#include "data_text/script/script_items_internal.hats"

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

fun fill{o,n,i:nat | o <= SZ_MAX; 4 * (i + n) <= o} .<n>. (
    left: int(n),
    output: !BufN(o),
    index: int(i),
    code: int
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = bufn_set32(output, index, code)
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

(* The public contract: an index outside the stored codes reads as zero. The owner (this module
   or the native analysis that builds ScriptItems) keeps no tie between n and the capacity, so
   the word is compared with the capacity once, here. *)
fn code_in{c:nat | c <= SZ_MAX}{i:int}(b: !BufN(c), n: int, i: int(i)):<> ScriptCode =
    if i < 0 then
        @{code = 0}
    else if i >= n then
        @{code = 0}
    else if i >= bufn_capacity(b) / 4 then
        @{code = 0}
    else
        @{code = bufn_get32(b, i)}

fn code_at{i:int}(b: &Buf >> _, n: int, index: int(i)):<> ScriptCode = let
    val () = buf_index_var(b)
    val r = code_in(b, n, index)
    val () = buf_unindex_var(b)
in
    r
end

implement script_items_code_at(items, index) =
    case+ items of
    | @ScriptItems(b, n) => let
            val r = code_at(b, n, index)
            prval () = fold@(items)
        in
            r
        end

(* The plain-int face for callers that hold the index unindexed (the native text analysis): the
   one lift of this module, kept until they hold an indexed one. *)
implement script_items_code(items, index) = script_items_code_at(items, airlock_int(index))

implement script_items_dispose(items) = let
    val+ ~ScriptItems(b, n) = items
in
    buf_free(b)
end
