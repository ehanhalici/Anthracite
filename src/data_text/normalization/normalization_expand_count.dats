#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_data.sats"

fn expanded_size(
    canonical: NormCount,
    compatibility: NormCount,
    scope: DecompositionScope
):<> NormCount =
    case+ scope of
    | CanonicalScope() => canonical
    | CompatibilityScope() => compatibility

fun count{k,i,f:nat | i <= f; f <= k} .<f-i>. (
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    scope: DecompositionScope,
    i: int(i),
    finish: int(f),
    total: NormCount
):<1> NormCount =
    if i >= finish then
        total
    else let
        val entry = normalization_entry_of(data, scalar_value_at(text, i))
        val next = normalization_count_sum_of(
            total,
            expanded_size(entry.canonical, entry.compatibility, scope)
        )
    in
        count(data, text, scope, normalization_next_index(i, finish), finish, next)
    end

implement normalization_expanded_count_of(data, text, start, finish, scope) =
    count(data, text, scope, start, finish, 0)
