#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "data_text/unicode/unicode_scalar.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_expand.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_data.sats"

(* The output index o only grows, and stays within the t scalars; a rejected expansion ends the
   walk with ~1 (the text is rejected). *)
fun decompose
    {k,i,f:nat | i <= f; f <= k}
    {t,sw,o:nat | sw <= NORMALIZATION_WORK_BOUND + 1; 1 <= sw; o <= t}
    {ls:addr}
    .<f-i>.
(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    scope: DecompositionScope,
    expanded: !ScalarTextOf(t),
    stack: !arrayptr(UnicodeScalar, ls, sw),
    sw: int(sw),
    i: int(i),
    finish: int(f),
    output: int(o)
):<1> [r:int | ~1 <= r; r <= t] int(r) =
    if i >= finish then
        output
    else let
        val span = @{start = scalar_start_at(text, i), finish = scalar_end_at(text, i)}
        val next = normalization_expand_scalar(
            data,
            scope,
            scalar_value_at(text, i),
            span,
            expanded,
            stack,
            sw,
            output
        )
    in
        if next < 0 then
            ~1
        else
            decompose(
                data,
                text,
                scope,
                expanded,
                stack,
                sw,
                normalization_next_index(i, finish),
                finish,
                next
            )
    end

(* The pending stack holds the table's longest expansion and one more scalar. *)
fn expand_text{k,s,f:nat | s <= f; f <= k}{t:nat | t <= NORMALIZATION_EXPANDED_BOUND}(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f),
    scope: DecompositionScope,
    t: int(t)
):<1> NormalizationExpansion = let
    val expanded = scalar_text_make(t, scalar_errors(text))
    val sw = normalization_expansion_limit(data) + 1
    val stack = mem_array_make_elt<UnicodeScalar>(g1int2uint_int_size(sw), 0)
    val actual = decompose(data, text, scope, expanded, stack, sw, start, finish, 0)
    val () = mem_array_free<UnicodeScalar>(stack, g1int2uint_int_size(sw))
in
    if actual = t then
        ExpandedText(NormalText(expanded))
    else let
        val () = scalar_dispose(expanded)
    in
        ExpansionRejected(NormLength())
    end
end

fn decompose_counted{k,s,f:nat | s <= f; f <= k}(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f),
    scope: DecompositionScope
):<1> NormalizationExpansion = let
    val total = normalization_expanded_count_of(data, text, start, finish, scope)
in
    if total < 0 then
        ExpansionRejected(NormLength())
    else
        expand_text(data, text, start, finish, scope, total)
end

implement normalization_decompose(data, text, scope) =
    decompose_counted(data, text, 0, scalar_count(text), scope)

(* The module's one gate for a range handed in as plain ints: lifted once, then the comparisons
   with 0 and the scalar count are the whole check (airlock_int states nothing). *)
fn range_gate(x: int):<> [v:int] int(v) = airlock_int(x)

implement normalization_decompose_range(data, text, start, finish, scope) = let
    val s = range_gate(start)
    val f = range_gate(finish)
in
    if s < 0 then
        ExpansionRejected(NormSource())
    else if f < s then
        ExpansionRejected(NormSource())
    else if f > scalar_count(text) then
        ExpansionRejected(NormSource())
    else
        decompose_counted(data, text, s, f, scope)
end
