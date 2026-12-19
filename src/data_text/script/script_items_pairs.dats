#include "data_text/script/script_items_internal.hats"

(* heads: one word per bracket row (n), stack: three words per open bracket
   (slot, scalar index, previous head). Every offset below is proven from the
   static counts of the workspace; the words read back from the stack are data
   (bracket slots and depths), checked once per popped record and rejected, not
   repaired, when they are out of range. *)
fun clear{h,n,i:nat | h <= SZ_MAX; 4 * (i + n) <= h} .<n>. (
    left: int(n),
    heads: !BufN(h),
    index: int(i)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = bufn_set32(heads, index, ~1)
    in
        clear(left - 1, heads, index + 1)
    end

implement script_items_pair_reset(w, total) =
    case+ w of
    | @ScriptItemsWorkspace(output, bounds, stack, heads, candidates) => let
            val () = clear(total, heads, 0)
        in
            fold@(w)
        end

fn kept{i,d:nat | d <= i + 1}(depth: int(d)):<> ScriptPair(i) =
    @{opening = ~1, depth = depth, status = ScriptPairKept()}

fn corrupt{i,d:nat | d <= i + 1}(depth: int(d)):<> ScriptPair(i) =
    @{opening = ~1, depth = depth, status = ScriptPairCorrupt()}

fn push{m,n,k,i,d,sl:nat | i < m; d <= i; sl < n}(
    w: !ScriptItemsWorkspace(m, n, k),
    slot: int(sl),
    depth: int(d),
    index: int(i)
):<!wrt> ScriptPair(i) =
    case+ w of
    | @ScriptItemsWorkspace(output, bounds, stack, heads, candidates) => let
            val at = 3 * depth
            val previous = bufn_get32(heads, slot)
            val () = bufn_set32(stack, at, slot)
            and () = bufn_set32(stack, at + 1, index)
            val () = bufn_set32(stack, at + 2, previous)
            and () = bufn_set32(heads, slot, depth)
            prval () = fold@(w)
        in
            kept{i,d + 1}(depth + 1)
        end

fun pop
    {s,h,n,m,left:nat | s <= SZ_MAX; h <= SZ_MAX}
    {idx:int | 12 * m <= s; 4 * n <= h; idx < m; left <= idx + 1}
    .<left>.
(
    left: int(left),
    stack: !BufN(s),
    heads: !BufN(h),
    total: int(n),
    m: int(m),
    index: int(idx)
):<!wrt> ScriptPairStatus =
    if left = 0 then
        ScriptPairKept()
    else let
        val slot = bufn_get32(stack, 3 * index)
        val previous = bufn_get32(stack, 3 * index + 2)
    in
        if slot < 0 then
            ScriptPairCorrupt()
        else if slot >= total then
            ScriptPairCorrupt()
        else let
            val () = bufn_set32(heads, slot, previous)
        in
            pop(left - 1, stack, heads, total, m, index - 1)
        end
    end

fn unwind
    {s,h,n,m,i,d:nat | s <= SZ_MAX; h <= SZ_MAX; 12 * m <= s; 4 * n <= h; i < m; d <= i}
    {x:int}
(
    stack: !BufN(s),
    heads: !BufN(h),
    total: int(n),
    m: int(m),
    index: int(i),
    matched: int(x),
    depth: int(d)
):<!wrt> ScriptPair(i) =
    if matched < 0 then
        kept{i,d}(depth)
    else if matched >= depth then
        corrupt{i,d}(depth)
    else let
        val opening = bufn_get32(stack, 3 * matched + 1)
        val status = pop(depth - matched, stack, heads, total, m, depth - 1)
    in
        @{opening = opening, depth = matched, status = status}
    end

fn close{m,n,k,i,d,sl:nat | i < m; d <= i; sl < n}(
    w: !ScriptItemsWorkspace(m, n, k),
    total: int(n),
    m: int(m),
    slot: int(sl),
    depth: int(d),
    index: int(i)
):<!wrt> ScriptPair(i) =
    case+ w of
    | @ScriptItemsWorkspace(output, bounds, stack, heads, candidates) => let
            val head = bufn_get32(heads, slot)
            val r = unwind(stack, heads, total, m, index, head, depth)
            prval () = fold@(w)
        in
            r
        end

fn opened{m,n,k,c,i,d:nat | 12 * n <= c; i < m; d <= i}(
    rows: !BufN(c),
    total: int(n),
    w: !ScriptItemsWorkspace(m, n, k),
    paired: int,
    depth: int(d),
    index: int(i)
):<1> ScriptPair(i) = let
    val slot = bidi_bracket_slot(rows, total, bidi_bracket_canonical(paired))
in
    if slot < 0 then
        corrupt{i,d}(depth)
    else
        push(w, slot, depth, index)
end

fn closed{m,n,k,c,i,d:nat | 12 * n <= c; i < m; d <= i}(
    rows: !BufN(c),
    total: int(n),
    w: !ScriptItemsWorkspace(m, n, k),
    m: int(m),
    cp: int,
    depth: int(d),
    index: int(i)
):<1> ScriptPair(i) = let
    val slot = bidi_bracket_slot(rows, total, bidi_bracket_canonical(cp))
in
    if slot < 0 then
        corrupt{i,d}(depth)
    else
        close(w, total, m, slot, depth, index)
end

fn classified{m,n,k,c,i,d:nat | 12 * n <= c; i < m; d <= i}(
    rows: !BufN(c),
    total: int(n),
    w: !ScriptItemsWorkspace(m, n, k),
    m: int(m),
    info: BracketInfo,
    cp: int,
    depth: int(d),
    index: int(i)
):<1> ScriptPair(i) =
    case+ info.kind of
    | NoBracket() => kept{i,d}(depth)
    | OpenBracket() => opened(rows, total, w, info.paired, depth, index)
    | CloseBracket() => closed(rows, total, w, m, cp, depth, index)

implement script_items_pair{m,n,k,c,i,d}(rows, total, w, m, cp, index, depth) = let
    val found = bidi_bracket_slot(rows, total, cp)
in
    if found < 0 then
        kept{i,d}(depth)
    else
        classified(rows, total, w, m, bidi_bracket_row(rows, total, found), cp, depth, index)
end

fn resolved{m,n,k,s:nat | s <= m}{x:int}(
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    opening: int(x),
    start: int(s)
):<> ScriptSet =
    if opening < 0 then
        set
    else if opening >= start then
        set
    else
        case+ w of
        | @ScriptItemsWorkspace(output, bounds, stack, heads, candidates) => let
                val cp = bufn_get32(output, opening)
                prval () = fold@(w)
            in
                @{kind = ScriptSingleton(), script = @{code = cp}, offset = 0, count = 1}
            end

implement script_items_pair_set(w, set, pair, start, index) = resolved(w, set, pair.opening, start)
