#include "data_text/script/script_items_internal.hats"

(* Every cluster ends strictly after it starts (j > i) and at most at m, so the
   walk is a real metric m-i; a missing boundary mark, a corrupt bracket stack
   or an exhausted budget ends it with the explicit ScriptItemsCapacity status. *)
fn failed{i,k:nat}(i: int(i)):<> @(bool, ScriptItemsState(i, k)) =
    @(false, script_items_initial{i,k}(i))

fn updated{i,j,k:nat | i < j}(
    state: ScriptItemsState(i, k),
    result: ScriptCandidate(k),
    pair: ScriptPair(i),
    j: int(j)
):<> @(bool, ScriptItemsState(j, k)) = let
    val @{start = s, count = c, preferred = p, depth = d} = state
    val @{count = rc, preferred = rp, status = rv} = result
    val @{opening = po, depth = pd, status = pv} = pair
in
    @(true, @{start = s, count = rc, preferred = rp, depth = pd})
end

fn reselected{m,n,k,i,j,s:nat | s <= i; i < j; j <= m}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    k: int(k),
    set: ScriptSet,
    start: int(s),
    index: int(i),
    chosen: ScriptCode,
    pair: ScriptPair(i),
    j: int(j),
    remaining: &Nat >> Nat
):<!wrt> @(bool, ScriptItemsState(j, k)) = let
    val () = script_items_fill(w, start, index, chosen)
    val fresh = script_items_candidate(data, w, k, set, 0, @{code = SCRIPT_COMMON}, remaining)
    val @{count = fc, preferred = fp, status = fv} = fresh
    val @{opening = po, depth = pd, status = pv} = pair
in
    case+ fv of
    | ScriptCandidateKept() => @(true, @{start = index, count = fc, preferred = fp, depth = pd})
    | ScriptCandidateOverBudget() => failed{j,k}(j)
end

fn step{m,n,k,i,j:nat | i < j; j <= m}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    k: int(k),
    set: ScriptSet,
    state: ScriptItemsState(i, k),
    pair: ScriptPair(i),
    index: int(i),
    j: int(j),
    remaining: &Nat >> Nat
):<!wrt> @(bool, ScriptItemsState(j, k)) = let
    val @{start = s, count = c, preferred = p, depth = d} = state
    val chosen = script_items_choice(w, c, p)
    val result = script_items_candidate(data, w, k, set, c, p, remaining)
    val @{count = rc, preferred = rp, status = rv} = result
in
    case+ rv of
    | ScriptCandidateOverBudget() => failed{j,k}(j)
    | ScriptCandidateKept() =>
        if rc > 0 then
            updated{i,j,k}(state, result, pair, j)
        else if c = 0 then
            updated{i,j,k}(state, result, pair, j)
        else
            reselected(data, w, k, set, s, index, chosen, pair, j, remaining)
end

fn boundary{m,j:nat | 1 <= j; j <= m}(
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    finish: int(j)
):<1> bool =
    bidi_is_paragraph_separator(bidi_class_of(property_value(
        bidi,
        scalar_value_at(text, finish - 1)
    )))

fn completed{m,n,k,i,f:nat | i <= f; f <= m}(
    w: !ScriptItemsWorkspace(m, n, k),
    total: int(n),
    finish: int(f),
    state: ScriptItemsState(i, k)
):<!wrt> ScriptItemsState(f, k) = let
    val @{start = s, count = c, preferred = p, depth = d} = state
    val chosen = script_items_choice(w, c, p)
    val () = script_items_fill(w, s, finish, chosen)
    and () = script_items_pair_reset(w, total)
in
    script_items_initial{f,k}(finish)
end

fn closing{m,n,k,j:nat | j <= m; 1 <= j}(
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    w: !ScriptItemsWorkspace(m, n, k),
    total: int(n),
    finish: int(j),
    next: ScriptItemsState(j, k)
):<1> ScriptItemsState(j, k) =
    if boundary(bidi, text, finish) then
        completed{m,n,k,j,j}(w, total, finish, next)
    else
        next

fun walk{m,n,k,c,i:nat | m <= SZ_MAX; 12 * n <= c; i <= m} .<m-i>. (
    data: !ScriptData,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    rows: !BufN(c),
    total: int(n),
    w: !ScriptItemsWorkspace(m, n, k),
    m: int(m),
    k: int(k),
    index: int(i),
    state: ScriptItemsState(i, k),
    remaining: &Nat >> Nat
):<1> ScriptItemsStatus =
    if index >= m then let
        val done = completed{m,n,k,i,i}(w, total, index, state)
    in
        ScriptItemsReady()
    end else let
        val @(found, finish, set) = script_items_cluster(data, text, w, m, index)
    in
        if not(found) then
            ScriptItemsCapacity()
        else if not(script_items_charge(remaining, finish - index + 1)) then
            ScriptItemsCapacity()
        else let
            val @{start = s, count = c0, preferred = p0, depth = d} = state
            val pair = script_items_pair(rows, total, w, m, scalar_value_at(text, index), index, d)
            val @{opening = po, depth = pd, status = pv} = pair
        in
            case+ pv of
            | ScriptPairCorrupt() => ScriptItemsCapacity()
            | ScriptPairKept() => let
                    val cell = script_items_pair_set(w, set, pair, s, index)
                    val @(ok, next) = step(data, w, k, cell, state, pair, index, finish, remaining)
                in
                    if not(ok) then
                        ScriptItemsCapacity()
                    else
                        walk(
                            data,
                            bidi,
                            text,
                            rows,
                            total,
                            w,
                            m,
                            k,
                            finish,
                            closing(bidi, text, w, total, finish, next),
                            remaining
                        )
                end
        end
    end

implement script_items_walk{m,n,k,c}(data, bidi, text, rows, total, w, m, k, remaining) =
    walk(data, bidi, text, rows, total, w, m, k, 0, script_items_initial{0,k}(0), remaining)
