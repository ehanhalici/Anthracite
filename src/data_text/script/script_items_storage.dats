#include "data_text/script/script_items_internal.hats"

fn finish{m,n,k:nat}(
    w: ScriptItemsWorkspace(m, n, k),
    status: ScriptItemsStatus,
    count: [c:nat] int(c)
):<1> ScriptItemsRead = let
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

(* A column of at least bytes bytes (never smaller than 1), a size like its request. *)
fn column{b:nat | b <= SZ_MAX}(bytes: int(b)):<1> [c:pos | b <= c; c <= SZ_MAX] BufN(c) =
    if bytes > 0 then
        bufn_make(bytes)
    else
        bufn_make(1)

(* m scalars, n bracket rows, k candidate slots, all inside the allocation limit (checked once in
   script_items_budget): every column is a size. *)
fn workspace{m,n,k,c,b:nat | 17 * m + 4 * n + 4 * k <= SCRIPT_ITEMS_LIMIT; 12 * n <= c; m + 1 <= b}(
    data: !ScriptData,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    rows: !BufN(c),
    total: int(n),
    m: int(m),
    k: int(k),
    bounds: BufN(b),
    remaining: &Nat >> Nat
):<1> ScriptItemsRead = let
    val output = column(4 * m)
    val stack = column(12 * m)
    val heads = column(4 * total)
    val candidates = column(4 * k)
    val w = ScriptItemsWorkspace(output, bounds, stack, heads, candidates)
    val () = script_items_pair_reset(w, total)
    val status = script_items_walk(data, bidi, text, rows, total, w, m, k, remaining)
in
    finish(w, status, m)
end

fn allocated{m,n,k,c:nat | 17 * m + 4 * n + 4 * k <= SCRIPT_ITEMS_LIMIT; 12 * n <= c}(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    rows: !BufN(c),
    total: int(n),
    m: int(m),
    k: int(k),
    remaining: &Nat >> Nat
):<1> ScriptItemsRead =
    workspace(data, bidi, text, rows, total, m, k, grapheme_boundaries(db, text), remaining)

(* The fixed words (one, the bracket heads and the candidates) and 17 bytes per scalar (output
   and stack words, a boundary byte) must fit the allocation limit. *)
fn checked{m,n,c,k:nat | 12 * n <= c; 4 * n <= SCRIPT_ITEMS_LIMIT; 4 * k <= SCRIPT_ITEMS_LIMIT}(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    rows: !BufN(c),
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
        allocated(data, db, bidi, text, rows, total, count, capacity, remaining)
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
    val+ BidiBrackets(rows, total) = brackets
in
    if capacity > SCRIPT_ITEMS_ALLOCATION_WORDS then
        ScriptItemsRejected(ScriptItemsCapacity())
    else if total > SCRIPT_ITEMS_ALLOCATION_WORDS then
        ScriptItemsRejected(ScriptItemsCapacity())
    else
        checked(data, db, bidi, text, rows, total, capacity, remaining)
end

implement script_items_budget(data, db, bidi, text, brackets, remaining) =
    bounded(data, db, bidi, text, brackets, remaining)

implement script_items_make(data, db, bidi, text, brackets) = let
    var remaining: Nat = SCRIPT_ITEMS_WORK_BUDGET
in
    script_items_budget(data, db, bidi, text, brackets, remaining)
end
