#include "data_text/script/script_items_internal.hats"

implement script_items_charge(remaining, cost) =
    if ilt(cost, 0) orelse ilt(remaining, cost) then
        false
    else let
        val () = remaining := isub(remaining, cost)
    in
        true
    end

implement script_items_wild(set) =
    case+ set.kind of
    | ScriptExplicitSet() => false
    | ScriptSingleton() =>
        ieq(set.script.code, SCRIPT_COMMON) orelse ieq(set.script.code, SCRIPT_INHERITED)

implement script_items_initial(start) =
    @{start = start, count = 0, preferred = @{code = SCRIPT_COMMON}, depth = 0}

fun fill{o,n,i:nat | 4 * (i + n) <= o} .<n>. (
    left: int(n),
    output: !BufN(o),
    index: int(i),
    code: int
): void =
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

(* The public contract: an index outside the stored codes reads as zero. *)
fun code_in{c:nat}(b: !BufN(c), n: int, index: int): ScriptCode = let
    val i = airlock_int(index)
in
    if i < 0 then
        @{code = 0}
    else if i >= n then
        @{code = 0}
    else if 4 * i + 4 <= bufn_capacity(b) then
        @{code = bufn_get32(b, i)}
    else
        @{code = 0}
end

fun code_at(b: &Buf >> _, n: int, index: int): ScriptCode = let
    val () = buf_index_var(b)
    val r = code_in(b, n, index)
    val () = buf_unindex_var(b)
in
    r
end

implement script_items_code(items, index) =
    case+ items of
    | @ScriptItems(b, n) => let
            val r = code_at(b, n, index)
            prval () = fold@(items)
        in
            r
        end

implement script_items_dispose(items) = let
    val+ ~ScriptItems(b, n) = items
in
    buf_free(b)
end
