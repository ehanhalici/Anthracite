#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_expand.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_data.sats"
#include "foundation/nat_ix.hats"

fun decompose{k,n,i:nat | i + n <= k}{t,c,sw:nat | 4 * sw <= c; 1 <= sw} .<n>. (
    n: int(n),
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    scope: DecompositionScope,
    cols: !ScalarCols(t),
    t: int(t),
    stack: !BufN(c),
    sw: int(sw),
    i: int(i),
    output: int
): int =
    if n = 0 then
        output
    else let
        val cp = scalar_value_at(text, i)
        val span = @{start = scalar_start_at(text, i), finish = scalar_end_at(text, i)}
        val next = normalization_expand_scalar(data, scope, cp, span, cols, t, stack, sw, output)
    in
        decompose(n - 1, data, text, scope, cols, t, stack, sw, i + 1, next)
    end

fun cols_make{n:nat}(n: int(n)): ScalarCols(n) =
    ScalarCols(bufn_make(4 * n + 4), bufn_make(4 * n + 4), bufn_make(4 * n + 4))

fun expand_sized{k,s,f,t,e:nat | s <= f; f <= k}(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f),
    scope: DecompositionScope,
    t: int(t),
    e: int(e)
): NormalizationExpansion = let
    val cols = cols_make(t)
    val stack = bufn_make(4 * e + 4)
    val actual = decompose(finish - start, data, text, scope, cols, t, stack, e + 1, start, 0)
    val () = bufn_free(stack)
in
    if ieq(actual, t) then
        ExpandedText(NormalText(cols, t, scalar_errors(text)))
    else let
        val+ ~ScalarCols(values, starts, ends) = cols
        val () = bufn_free(values)
        and () = bufn_free(starts)
        and () = bufn_free(ends)
    in
        ExpansionRejected(NormLength())
    end
end

(* The stack capacity is the table header's expansion bound; a negative one is no table. *)
fun expand_text{k,s,f,t:nat | s <= f; f <= k}(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f),
    scope: DecompositionScope,
    t: int(t)
): NormalizationExpansion = let
    val header = normalization_header(data)
in
    case+ nat_ix(header.expansion) of
    | ~Some_vt(e) => expand_sized(data, text, start, finish, scope, t, e)
    | ~None_vt() => ExpansionRejected(NormHeader())
end

implement normalization_decompose(data, text, scope) =
    normalization_decompose_range(data, text, 0, scalar_count(text), scope)

fun decompose_checked{k,s,f:nat | s <= f}(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f),
    scope: DecompositionScope
): NormalizationExpansion =
    if finish > scalar_count(text) then
        ExpansionRejected(NormSource())
    else let
        val total =
            airlock_int(normalization_expanded_count_range(data, text, start, finish, scope))
    in
        if total < 0 then
            ExpansionRejected(NormLength())
        else
            expand_text(data, text, start, finish, scope, total)
    end

implement normalization_decompose_range(data, text, start, finish, scope) = let
    val s = airlock_int(start)
    val f = airlock_int(finish)
in
    if s < 0 then
        ExpansionRejected(NormSource())
    else if f < s then
        ExpansionRejected(NormSource())
    else
        decompose_checked(data, text, s, f, scope)
end
