#include "data_text/script/script_items_internal.hats"

vtypedef Codes(l:addr,k:int) = arrayptr(ScriptValue, l, k)

fn code_get{l:addr}{k,i:nat | i < k}(b: !Codes(l, k), i: int(i)):<> ScriptValue =
    arrayptr_get_at<ScriptValue>(b, g1int2uint_int_size(i))

fn code_set{l:addr}{k,i:nat | i < k}(b: !Codes(l, k), i: int(i), code: ScriptValue):<!wrt> void =
    arrayptr_set_at<ScriptValue>(b, g1int2uint_int_size(i), code)

fun member{l:addr}{k,n,i:nat | k <= SZ_MAX; i + n <= k} .<n>. (
    left: int(n),
    b: !Codes(l, k),
    index: int(i),
    code: ScriptValue
):<> bool =
    if left = 0 then
        false
    else
        code_get(b, index) = code orelse member(left - 1, b, index + 1, code)

fn first{l:addr}{k,n:nat | k <= SZ_MAX; 1 <= n; n <= k}(
    b: !Codes(l, k),
    count: int(n),
    preferred: ScriptCode
):<> ScriptCode =
    if member(count, b, 0, preferred.code) then
        preferred
    else
        @{code = code_get(b, 0)}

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

fun copy{l:addr}{k,n,i:nat | k <= SZ_MAX; i + n <= k} .<n>. (
    left: int(n),
    data: !ScriptData,
    b: !Codes(l, k),
    set: ScriptSet,
    index: int(i)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val code = script_data_at(data, set, index)
        val () = code_set(b, index, code.code)
    in
        copy(left - 1, data, b, set, index + 1)
    end

fun filter{l:addr}{k,n,i,o:nat | k <= SZ_MAX; o <= i; i + n <= k} .<n>. (
    left: int(n),
    data: !ScriptData,
    b: !Codes(l, k),
    set: ScriptSet,
    index: int(i),
    out: int(o)
):<!wrt> [r:nat | r <= o + n] int(r) =
    if left = 0 then
        out
    else let
        val code = @{code = code_get(b, index)}
        val keep = script_data_contains(data, set, code)
    in
        if keep then let
            val () = code_set(b, out, code.code)
        in
            filter(left - 1, data, b, set, index + 1, out + 1)
        end else
            filter(left - 1, data, b, set, index + 1, out)
    end

fn rejected{k:nat}(set: ScriptSet):<> ScriptCandidate(k) =
    @{count = 0, preferred = set.script, status = ScriptCandidateOverBudget()}

fn copied{m,n,k,s:nat | s <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    size: int(s)
):<!wrt> ScriptCandidate(k) = let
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
    @{count = size, preferred = preferred, status = ScriptCandidateKept()}
end

(* The explicit set size is data: one plain check against the static capacity k. *)
fn sized{m,n,k,s:nat}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    k: int(k),
    set: ScriptSet,
    size: int(s)
):<!wrt> ScriptCandidate(k) =
    if size > k then
        rejected{k}(set)
    else
        copied(data, w, set, size)

(* A fresh run copies the set: 2 steps per member. *)
fn started{m,n,k:nat}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    k: int(k),
    set: ScriptSet,
    remaining: &Nat >> Nat
):<!wrt> ScriptCandidate(k) = let
    val size = set.count
in
    if not(script_items_charge(remaining, 2 * size)) then
        rejected{k}(set)
    else
        sized(data, w, k, set, size)
end

fn kept_of{m,n,k,c:nat | c <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    count: int(c)
):<!wrt> [r:nat | r <= c] int(r) =
    case+ w of
    | @ScriptItemsWorkspace(output, bounds, stack, heads, b) => let
            val r = filter(count, data, b, set, 0, 0)
            prval () = fold@(w)
        in
            r
        end

fn filtered{m,n,k,c:nat | c <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    preferred: ScriptCode,
    count: int(c)
):<!wrt> ScriptCandidate(k) = let
    val kept = kept_of(data, w, set, count)
    val chosen = script_items_choice(w, kept, preferred)
in
    @{count = kept, preferred = chosen, status = ScriptCandidateKept()}
end

fn over{k,c:nat | c <= k}(count: int(c), preferred: ScriptCode):<> ScriptCandidate(k) =
    @{count = count, preferred = preferred, status = ScriptCandidateOverBudget()}

(* Each kept candidate is tested against the set's members: count * (set.count + 2) steps. *)
fn narrowed{m,n,k,c:nat | c <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    preferred: ScriptCode,
    count: int(c),
    remaining: &Nat >> Nat
):<!wrt> ScriptCandidate(k) = let
    val left = script_charged(count, set.count + 2, remaining)
in
    if left < 0 then
        over{k,c}(count, preferred)
    else let
        val () = remaining := left
    in
        filtered(data, w, set, preferred, count)
    end
end

implement script_items_candidate(data, w, k, set, count, preferred, remaining) =
    if script_items_wild(set) then
        @{count = count, preferred = preferred, status = ScriptCandidateKept()}
    else if count = 0 then
        started(data, w, k, set, remaining)
    else
        narrowed(data, w, set, preferred, count, remaining)
