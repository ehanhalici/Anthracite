#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_data.sats"

fun expanded_size(row: NormalizationRow, scope: DecompositionScope): int =
    case+ scope of
    | CanonicalScope() => row.canonical
    | CompatibilityScope() => row.compatibility

fun count{k,n,i:nat | i + n <= k}{t:int | t >= ~1} .<n>. (
    n: int(n),
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    scope: DecompositionScope,
    i: int(i),
    total: int(t)
): [c:int | c >= ~1] int(c) =
    if n = 0 then
        total
    else let
        val row = normalization_info(data, scalar_value_at(text, i))
        val next = normalization_count_sum(total, expanded_size(row, scope))
    in
        count(n - 1, data, text, scope, i + 1, next)
    end

implement normalization_expanded_count(data, text, scope) =
    normalization_expanded_count_range(data, text, 0, scalar_count(text), scope)

implement normalization_expanded_count_range(data, text, start, finish, scope) = let
    val s = airlock_int(start)
    val f = airlock_int(finish)
in
    if s < 0 then
        ~1
    else if f < s then
        ~1
    else if f > scalar_count(text) then
        ~1
    else
        count(f - s, data, text, scope, s, 0)
end
