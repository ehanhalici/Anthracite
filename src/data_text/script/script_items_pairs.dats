#include "data_text/script/script_items_internal.hats"

(* heads: one entry per bracket row (n), stack: one entry per open bracket. Every index below is
   proven from the static counts of the workspace and every entry is typed, so what is popped is
   a bracket row and a scalar index; only a head that is not below the current depth is still
   data, tested where a pair closes and rejected, not repaired. *)
vtypedef Stack(l:addr,m:int,n:int) = arrayptr(ScriptBracket(m, n), l, m)
vtypedef Heads(l:addr,m:int,n:int) = arrayptr(ScriptHead(m), l, n)

fn head_get{l:addr}{m,n,i:nat | i < n}(heads: !Heads(l, m, n), i: int(i)):<> ScriptHead(m) =
    arrayptr_get_at<ScriptHead(m)>(heads, g1int2uint_int_size(i))

fn head_set{l:addr}{m,n:nat}{i:nat | i < n}(
    heads: !Heads(l, m, n),
    i: int(i),
    head: ScriptHead(m)
):<!wrt> void = arrayptr_set_at<ScriptHead(m)>(heads, g1int2uint_int_size(i), head)

fun clear{l:addr}{m,h,n,i:nat | h <= SZ_MAX; i + n <= h} .<n>. (
    left: int(n),
    heads: !Heads(l, m, h),
    index: int(i)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = head_set{l}{m,h}(heads, index, ~1)
    in
        clear{l}{m,h,n - 1,i + 1}(left - 1, heads, index + 1)
    end

implement script_items_pair_reset{m,n,k}(w, total) = let
    val+ ScriptItemsWorkspace(output, bounds, stack, heads, candidates) = w
in
    clear{..}{m,n,n,0}(total, heads, 0)
end

fn kept{m,i,d:nat | d <= i + 1}(depth: int(d)):<> ScriptPair(m, i) =
    @{opening = ~1, depth = depth, status = ScriptPairKept()}

fn corrupt{m,i,d:nat | d <= i + 1}(depth: int(d)):<> ScriptPair(m, i) =
    @{opening = ~1, depth = depth, status = ScriptPairCorrupt()}

fn push{m,n,k,i,d,sl:nat | i < m; d <= i; sl < n}(
    w: !ScriptItemsWorkspace(m, n, k),
    slot: int(sl),
    depth: int(d),
    index: int(i)
):<!wrt> ScriptPair(m, i) = let
    val+ ScriptItemsWorkspace(output, bounds, stack, heads, candidates) = w
    val previous = head_get{..}{m,n,sl}(heads, slot)
    val open_bracket: ScriptBracket(m, n) = @{slot = slot, index = index, previous = previous}
    val () = arrayptr_set_at<ScriptBracket(m,n)>(stack, g1int2uint_int_size(depth), open_bracket)
    val () = head_set{..}{m,n}(heads, slot, depth)
in
    kept{m,i,d + 1}(depth + 1)
end

(* The entries index, index - 1 ... of the stack close: each gives its row's head back. *)
fun pop{ls,lh:addr}{n,m,left:nat | m <= SZ_MAX}{idx:int | idx < m; left <= idx + 1} .<left>. (
    left: int(left),
    stack: !Stack(ls, m, n),
    heads: !Heads(lh, m, n),
    index: int(idx)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val top = arrayptr_get_at<ScriptBracket(m,n)>(stack, g1int2uint_int_size(index))
        val slot = top.slot
        val () = head_set{lh}{m,n}(heads, slot, top.previous)
    in
        pop(left - 1, stack, heads, index - 1)
    end

fn close{m,n,k,i,d,sl:nat | i < m; d <= i; sl < n}(
    w: !ScriptItemsWorkspace(m, n, k),
    slot: int(sl),
    depth: int(d),
    index: int(i)
):<!wrt> ScriptPair(m, i) = let
    val+ ScriptItemsWorkspace(output, bounds, stack, heads, candidates) = w
    val matched = head_get{..}{m,n,sl}(heads, slot)
in
    if matched < 0 then
        kept{m,i,d}(depth)
    else if matched >= depth then
        corrupt{m,i,d}(depth)
    else let
        val opened = arrayptr_get_at<ScriptBracket(m,n)>(stack, g1int2uint_int_size(matched))
        val () = pop(depth - matched, stack, heads, depth - 1)
    in
        @{opening = opened.index, depth = matched, status = ScriptPairKept()}
    end
end

fn opened{m,n,k,i,d:nat | i < m; d <= i}(
    brackets: !BidiBracketsOf(n),
    w: !ScriptItemsWorkspace(m, n, k),
    paired: UnicodeScalar,
    depth: int(d),
    index: int(i)
):<1> ScriptPair(m, i) = let
    val slot = bidi_bracket_slot(brackets, bidi_bracket_canonical(paired))
in
    if slot < 0 then
        corrupt{m,i,d}(depth)
    else
        push(w, slot, depth, index)
end

fn closed{m,n,k,i,d:nat | i < m; d <= i}(
    brackets: !BidiBracketsOf(n),
    w: !ScriptItemsWorkspace(m, n, k),
    cp: UnicodeScalar,
    depth: int(d),
    index: int(i)
):<1> ScriptPair(m, i) = let
    val slot = bidi_bracket_slot(brackets, bidi_bracket_canonical(cp))
in
    if slot < 0 then
        corrupt{m,i,d}(depth)
    else
        close(w, slot, depth, index)
end

implement script_items_pair{m,n,k,i,d}(brackets, w, cp, index, depth) = let
    val found = bidi_bracket_slot(brackets, cp)
in
    if found < 0 then
        kept{m,i,d}(depth)
    else let
        val info = bidi_bracket_row(brackets, found)
    in
        case+ info.kind of
        | NoBracket() => kept{m,i,d}(depth)
        | OpenBracket() => opened(brackets, w, info.paired, depth, index)
        | CloseBracket() => closed(brackets, w, cp, depth, index)
    end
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
    else let
        val+ ScriptItemsWorkspace(output, bounds, stack, heads, candidates) = w
        val code = arrayptr_get_at<ScriptValue>(output, g1int2uint_int_size(opening))
    in
        @{kind = ScriptSingleton(), script = @{code = code}, offset = 0, count = 1}
    end

implement script_items_pair_set(w, set, pair, start, index) = resolved(w, set, pair.opening, start)
