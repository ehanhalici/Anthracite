#include "data_text/script/script_items_internal.hats"
#include "data_text/private/buf_slot.hats"

fun finish{m,n,k:nat}(
    w: ScriptItemsWorkspace(m, n, k),
    status: ScriptItemsStatus,
    count: [c:nat] int(c)
): ScriptItemsRead = let
    val+ ~ScriptItemsWorkspace(output, bounds, stack, heads, candidates) = w
    val () = bufn_free(bounds)
    and () = bufn_free(stack)
    and () = bufn_free(heads)
    and () = bufn_free(candidates)
in
    case+ status of
    | ScriptItemsReady() => ScriptItemsAccepted(ScriptItems(buf_index_close(output), count))
    | ScriptItemsCapacity() => let
            val () = bufn_free(output)
        in
            ScriptItemsRejected(status)
        end
end

fun workspace{m,n,k,c:nat | 12 * n <= c}(
    data: !ScriptData,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    rows: !BufN(c),
    total: int(n),
    m: int(m),
    k: int(k),
    bounds: [b:nat | m + 1 <= b] BufN(b),
    remaining: &int >> int
): ScriptItemsRead = let
    val [o:int] output = alloc(4 * m)
    val [s:int] stack = alloc(12 * m)
    val [h:int] heads = alloc(4 * total)
    val [q:int] candidates = alloc(4 * k)
    val w = ScriptItemsWorkspace(output, bounds, stack, heads, candidates)
    val () = script_items_pair_reset(w, total)
    val status = script_items_walk(data, bidi, text, rows, total, w, m, k, remaining)
in
    finish(w, status, m)
end

(* The boundary marks cover m+1 positions; anything shorter is rejected, not read. *)
fun marked{m,n,k,c:nat | 12 * n <= c}(
    data: !ScriptData,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    rows: !BufN(c),
    total: int(n),
    m: int(m),
    k: int(k),
    bounds: [b:nat] BufN(b),
    remaining: &int >> int
): ScriptItemsRead =
    if bufn_capacity(bounds) >= m + 1 then
        workspace(data, bidi, text, rows, total, m, k, bounds, remaining)
    else let
        val () = bufn_free(bounds)
    in
        ScriptItemsRejected(ScriptItemsCapacity())
    end

fun allocated(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarText,
    brackets: !BidiBrackets,
    remaining: &int >> int
): ScriptItemsRead = let
    val+ BidiBrackets(rows, total) = brackets
    val m = scalar_count(text)
    val [k:int] k = script_data_capacity(data)
in
    marked(data, bidi, text, rows, total, m, k, grapheme_boundaries(db, text), remaining)
end

fun checked(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarText,
    brackets: !BidiBrackets,
    remaining: &int >> int
): ScriptItemsRead = let
    val count = scalar_count(text)
    val capacity = script_data_capacity(data)
    val+ BidiBrackets(rows, total) = brackets
    val fixed = iadd(iadd(1, imul(total, 4)), imul(capacity, 4))
in
    if igt(fixed, SCRIPT_ITEMS_ALLOCATION_LIMIT)
        orelse igt(count, idiv(isub(SCRIPT_ITEMS_ALLOCATION_LIMIT, fixed), 17))
    then
        ScriptItemsRejected(ScriptItemsCapacity())
    else
        allocated(data, db, bidi, text, brackets, remaining)
end

implement script_items_budget(data, db, bidi, text, brackets, remaining) = let
    val capacity = script_data_capacity(data)
    val+ BidiBrackets(rows, total) = brackets
in
    if igt(capacity, idiv(SCRIPT_ITEMS_ALLOCATION_LIMIT, 4))
        orelse igt(total, idiv(SCRIPT_ITEMS_ALLOCATION_LIMIT, 4))
    then
        ScriptItemsRejected(ScriptItemsCapacity())
    else
        checked(data, db, bidi, text, brackets, remaining)
end

implement script_items_make(data, db, bidi, text, brackets) = let
    var remaining: int = SCRIPT_ITEMS_WORK_BUDGET
in
    script_items_budget(data, db, bidi, text, brackets, remaining)
end
