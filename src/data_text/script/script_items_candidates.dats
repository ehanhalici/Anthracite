#include "data_text/script/script_items_internal.hats"

fun member{c,n,i:nat | 4 * (i + n) <= c} .<n>. (
    left: int(n),
    b: !BufN(c),
    index: int(i),
    code: int
): bool =
    if left = 0 then
        false
    else
        ieq(bufn_get32(b, index), code) orelse member{c,n - 1,i + 1}(left - 1, b, index + 1, code)

fun first{c,n:nat | 1 <= n; 4 * n <= c}(
    b: !BufN(c),
    count: int(n),
    preferred: ScriptCode
): ScriptCode =
    if member(count, b, 0, preferred.code) then
        preferred
    else
        @{code = bufn_get32(b, 0)}

implement script_items_choice(w, count, preferred) =
    case+ w of
    | @ScriptItemsWorkspace(output, bounds, stack, heads, b) => let
            val r: ScriptCode =
                if count = 0 then
                    @{code = SCRIPT_COMMON}
                else
                    first(b, count, preferred)
            prval () = fold@(w)
        in
            r
        end

fun copy{c,n,i:nat | 4 * (i + n) <= c} .<n>. (
    left: int(n),
    data: !ScriptData,
    b: !BufN(c),
    set: ScriptSet,
    index: int(i)
): void =
    if left = 0 then
        ()
    else let
        val code = script_data_at(data, set, index)
        val () = bufn_set32(b, index, code.code)
    in
        copy{c,n - 1,i + 1}(left - 1, data, b, set, index + 1)
    end

fun filter{c,n,i,o:nat | o <= i; 4 * (i + n) <= c} .<n>. (
    left: int(n),
    data: !ScriptData,
    b: !BufN(c),
    set: ScriptSet,
    index: int(i),
    out: int(o)
): [r:nat | r <= o + n] int(r) =
    if left = 0 then
        out
    else let
        val code = @{code = bufn_get32(b, index)}
        val keep = script_data_contains(data, set, code)
    in
        if keep then let
            val () = bufn_set32(b, out, code.code)
        in
            filter{c,n - 1,i + 1,o + 1}(left - 1, data, b, set, index + 1, out + 1)
        end else
            filter{c,n - 1,i + 1,o}(left - 1, data, b, set, index + 1, out)
    end

fun rejected{k:nat}(set: ScriptSet): ScriptCandidate(k) =
    @{count = 0, preferred = set.script, valid = false}

fun copied{m,n,k,s:nat | s <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    size: int(s)
): ScriptCandidate(k) = let
    val () = (
        case+ w of
        | @ScriptItemsWorkspace(output, bounds, stack, heads, b) => let
                val () = copy(size, data, b, set, 0)
            in
                fold@(w)
            end
    )
    val preferred = script_items_choice(w, size, set.script)
in
    @{count = size, preferred = preferred, valid = true}
end

(* The explicit set size is data: one plain check against the static capacity k. *)
fun sized{m,n,k:nat}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    k: int(k),
    set: ScriptSet
): ScriptCandidate(k) = let
    val size = airlock_int(set.count)
in
    if size < 0 then
        rejected{k}(set)
    else if size > k then
        rejected{k}(set)
    else
        copied(data, w, set, size)
end

fun started{m,n,k:nat}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    k: int(k),
    set: ScriptSet,
    remaining: &int >> int
): ScriptCandidate(k) =
    if not(script_items_charge(remaining, imul(set.count, 2))) then
        rejected{k}(set)
    else
        sized(data, w, k, set)

fun kept_of{m,n,k,c:nat | c <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    count: int(c)
): [r:nat | r <= c] int(r) =
    case+ w of
    | @ScriptItemsWorkspace(output, bounds, stack, heads, b) => let
            val r = filter(count, data, b, set, 0, 0)
            prval () = fold@(w)
        in
            r
        end

fun filtered{m,n,k,c:nat | c <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    preferred: ScriptCode,
    count: int(c)
): ScriptCandidate(k) = let
    val kept = kept_of(data, w, set, count)
    val chosen = script_items_choice(w, kept, preferred)
in
    @{count = kept, preferred = chosen, valid = true}
end

fun narrowed{m,n,k,c:nat | c <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    preferred: ScriptCode,
    count: int(c),
    remaining: &int >> int
): ScriptCandidate(k) = let
    val width = iadd(set.count, 2)
in
    if igt(count, idiv(remaining, width)) then
        @{count = count, preferred = preferred, valid = false}
    else let
        val () = remaining := isub(remaining, imul(count, width))
    in
        filtered(data, w, set, preferred, count)
    end
end

implement script_items_candidate(data, w, k, set, count, preferred, remaining) =
    if script_items_wild(set) then
        @{count = count, preferred = preferred, valid = true}
    else if count = 0 then
        started(data, w, k, set, remaining)
    else
        narrowed(data, w, set, preferred, count, remaining)
