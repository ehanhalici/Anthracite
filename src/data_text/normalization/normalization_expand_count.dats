#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_data.sats"

fn expanded_size(entry: NormalizationEntry, scope: DecompositionScope):<> I32 =
    case+ scope of
    | CanonicalScope() => entry.canonical
    | CompatibilityScope() => entry.compatibility

fun count{k,i,f:nat | i <= f; f <= k} .<f-i>. (
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    scope: DecompositionScope,
    i: int(i),
    finish: int(f),
    total: NormCount
): NormCount =
    if i >= finish then
        total
    else let
        val entry = normalization_entry_of(data, scalar_value_at(text, i))
        val next = normalization_count_sum_of(total, expanded_size(entry, scope))
    in
        count(data, text, scope, normalization_next_index(i, finish), finish, next)
    end

implement normalization_expanded_count_of(data, text, start, finish, scope) =
    count(data, text, scope, start, finish, 0)

implement normalization_expanded_count(data, text, scope) =
    normalization_expanded_count_of(data, text, 0, scalar_count(text), scope)

(* The module's one gate for a range handed in as plain ints: lifted once, then the comparisons
   with 0 and the scalar count are the whole check (airlock_int states nothing). *)
fn range_gate(x: int):<> [v:int] int(v) = airlock_int(x)

implement normalization_expanded_count_range(data, text, start, finish, scope) = let
    val s = range_gate(start)
    val f = range_gate(finish)
in
    if s < 0 then
        ~1
    else if f < s then
        ~1
    else if f > scalar_count(text) then
        ~1
    else
        normalization_expanded_count_of(data, text, s, f, scope)
end
