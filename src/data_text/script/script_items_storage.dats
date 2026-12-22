#include "data_text/script/script_items_internal.hats"
#include "mem_array.hats"

fn finish{m,n,k:nat}(
    w: ScriptItemsWorkspace(m, n, k),
    status: ScriptItemsStatus,
    count: int(m),
    total: int(n),
    k: int(k)
):<1> ScriptItemsRead = let
    val+ ~ScriptItemsWorkspace(output, bounds, stack, heads, candidates) = w
    val () = bufn_free(bounds)
    val () = mem_array_free<ScriptBracket(m,n)>(stack, g1int2uint_int_size(count))
    val () = mem_array_free<ScriptHead(m)>(heads, g1int2uint_int_size(total))
    val () = mem_array_free<ScriptValue>(candidates, g1int2uint_int_size(k))
in
    case+ status of
    | ScriptItemsReady() => ScriptItemsAccepted(ScriptItems(output, count))
    | ScriptItemsCapacity() => let
            val () = mem_array_free<ScriptValue>(output, g1int2uint_int_size(count))
        in
            ScriptItemsRejected(status)
        end
end

(* The open brackets of m scalars; the first entry's witness is scalar 0 and row 0, so a text of no
   scalars has the empty column (n > 0: a bracket table is never empty). *)
fn stack_column{m:nat | m <= SZ_MAX}{n:pos}(
    count: int(m)
):<1> [l:addr] arrayptr(ScriptBracket(m, n), l, m) =
    if count > 0 then
        mem_array_make_elt<ScriptBracket(m,n)>(
            g1int2uint_int_size(count),
            @{slot = 0, index = 0, previous = ~1}
        )
    else
        mem_array_make_list_vt<ScriptBracket(m,n)>(count, list_vt_nil())

(* m scalars, n bracket rows, k candidate slots, all inside the allocation limit (checked once in
   script_items_budget): every column is a size. *)
fn workspace{m,n,k,b:nat | 0 < n; 17 * m + 4 * n + 4 * k <= SCRIPT_ITEMS_LIMIT; m + 1 <= b}(
    data: !ScriptData,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    brackets: !BidiBracketsOf(n),
    m: int(m),
    k: int(k),
    bounds: BufN(b),
    remaining: &Nat >> Nat
):<1> ScriptItemsRead = let
    val total = bidi_bracket_count(brackets)
    val output = mem_array_make_elt<ScriptValue>(g1int2uint_int_size(m), 0)
    val stack = stack_column{m}{n}(m)
    val heads = mem_array_make_elt<ScriptHead(m)>(g1int2uint_int_size(total), ~1)
    val candidates = mem_array_make_elt<ScriptValue>(g1int2uint_int_size(k), 0)
    val w = ScriptItemsWorkspace{m,n,k}(output, bounds, stack, heads, candidates)
    val status = script_items_walk(data, bidi, text, brackets, w, m, k, remaining)
in
    finish(w, status, m, total, k)
end

fn allocated{m,n,k:nat | 0 < n; 17 * m + 4 * n + 4 * k <= SCRIPT_ITEMS_LIMIT}(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    brackets: !BidiBracketsOf(n),
    m: int(m),
    k: int(k),
    remaining: &Nat >> Nat
):<1> ScriptItemsRead =
    workspace(data, bidi, text, brackets, m, k, grapheme_boundaries(db, text), remaining)

(* The fixed words (one, the bracket heads and the candidates) and 17 bytes per scalar (output
   and stack words, a boundary byte) must fit the allocation limit. *)
fn checked{m,n,k:nat | 0 < n; 4 * n <= SCRIPT_ITEMS_LIMIT; 4 * k <= SCRIPT_ITEMS_LIMIT}(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    brackets: !BidiBracketsOf(n),
    total: int(n),
    capacity: int(k),
    remaining: &Nat >> Nat
):<1> ScriptItemsRead = let
    val count = scalar_count(text)
    val fixed = 1 + 4 * total + 4 * capacity
in
    if fixed > SCRIPT_ITEMS_ALLOCATION_LIMIT then
        ScriptItemsRejected(ScriptItemsCapacity())
    else if count > (SCRIPT_ITEMS_ALLOCATION_LIMIT - fixed) / 17 then
        ScriptItemsRejected(ScriptItemsCapacity())
    else
        allocated(data, db, bidi, text, brackets, count, capacity, remaining)
end

fn bounded{m:nat}(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    brackets: !BidiBrackets,
    remaining: &Nat >> Nat
):<1> ScriptItemsRead = let
    val capacity = script_data_capacity(data)
    val total = bidi_bracket_count(brackets)
in
    if capacity > SCRIPT_ITEMS_ALLOCATION_WORDS then
        ScriptItemsRejected(ScriptItemsCapacity())
    else if total > SCRIPT_ITEMS_ALLOCATION_WORDS then
        ScriptItemsRejected(ScriptItemsCapacity())
    else
        checked(data, db, bidi, text, brackets, total, capacity, remaining)
end

implement script_items_budget(data, db, bidi, text, brackets, remaining) =
    bounded(data, db, bidi, text, brackets, remaining)

implement script_items_make(data, db, bidi, text, brackets) = let
    var remaining: Nat = SCRIPT_ITEMS_WORK_BUDGET
in
    script_items_budget(data, db, bidi, text, brackets, remaining)
end
