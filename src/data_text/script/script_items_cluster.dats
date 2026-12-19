#include "data_text/script/script_items_internal.hats"

(* The first boundary mark at or after index; the bounds hold m+1 marks, so
   every probe is a proven byte offset. false: no mark up to the end. *)
fun scan{m,b,i:nat | m <= SZ_MAX; m + 1 <= b; i <= m} .<m-i>. (
    bounds: !BufN(b),
    m: int(m),
    index: int(i)
):<> [j:int | i <= j; j <= m] @(bool, int(j)) =
    if bufn_get(bounds, index) = 1 then
        @(true, index)
    else if index < m then
        scan(bounds, m, index + 1)
    else
        @(false, index)

fun representative{m,n,i:nat | m <= SZ_MAX; i + n <= m} .<n>. (
    left: int(n),
    data: !ScriptData,
    text: !ScalarTextOf(m),
    index: int(i),
    saved: ScriptSet
):<1> ScriptSet =
    if left = 0 then
        saved
    else let
        val set = script_data_set(data, scalar_value_at(text, index))
        val ordinary = set.script.code = SCRIPT_COMMON orelse set.script.code = SCRIPT_INHERITED
    in
        if not(ordinary) then
            set
        else let
            val next =
                if script_items_wild(saved) andalso not(script_items_wild(set)) then
                    set
                else
                    saved
        in
            representative(left - 1, data, text, index + 1, next)
        end
    end

fn grouped{m,i,j:nat | m <= SZ_MAX; i < j; j <= m}(
    data: !ScriptData,
    text: !ScalarTextOf(m),
    start: int(i),
    finish: int(j)
):<1> ScriptSet =
    representative(
        finish - start,
        data,
        text,
        start,
        script_data_set(data, scalar_value_at(text, start))
    )

fn probe{m,n,k,i:nat | i < m}(
    w: !ScriptItemsWorkspace(m, n, k),
    m: int(m),
    start: int(i)
):<> [j:int | i < j; j <= m] @(bool, int(j)) =
    case+ w of
    | @ScriptItemsWorkspace(output, bounds, stack, heads, candidates) => let
            val r = scan(bounds, m, start + 1)
            prval () = fold@(w)
        in
            r
        end

implement script_items_cluster{m,n,k,i}(data, text, w, m, start) = let
    val @(found, finish) = probe(w, m, start)
in
    @(found, finish, grouped(data, text, start, finish))
end
