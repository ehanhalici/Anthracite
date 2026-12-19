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
staload "data_text/normalization/normalization_expand.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_data.sats"

(* The output index o only grows, and stays within the t scalars; a rejected expansion ends the
   walk with ~1 (the text is rejected). *)
fun decompose
    {k,i,f:nat | i <= f; f <= k}
    {t,c,sw:nat |
        4 * sw <= c;
        sw <= NORMALIZATION_WORK_BOUND + 1;
        1 <= sw;
        t <= NORMALIZATION_EXPANDED_BOUND
    }
    {o:nat | o <= t}
    .<f-i>.
(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    scope: DecompositionScope,
    cols: !ScalarCols(t),
    t: int(t),
    stack: !BufN(c),
    sw: int(sw),
    i: int(i),
    finish: int(f),
    output: int(o)
):<1> [r:int | ~1 <= r; r <= t] int(r) =
    if i >= finish then
        output
    else let
        val cp = scalar_value_at(text, i)
        val span = @{start = scalar_start_at(text, i), finish = scalar_end_at(text, i)}
        val next = normalization_expand_scalar(data, scope, cp, span, cols, t, stack, sw, output)
    in
        if next < 0 then
            ~1
        else
            decompose(
                data,
                text,
                scope,
                cols,
                t,
                stack,
                sw,
                normalization_next_index(i, finish),
                finish,
                next
            )
    end

fn cols_make{n:nat | n <= NORMALIZATION_EXPANDED_BOUND}(n: int(n)):<1> ScalarCols(n) =
    ScalarCols(bufn_make(4 * n + 4), bufn_make(4 * n + 4), bufn_make(4 * n + 4))

fn expand_sized
    {k,s,f:nat | s <= f; f <= k}
    {t:nat | t <= NORMALIZATION_EXPANDED_BOUND}
    {e:nat | e <= NORMALIZATION_WORK_BOUND}
(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f),
    scope: DecompositionScope,
    t: int(t),
    e: int(e)
):<1> NormalizationExpansion = let
    val cols = cols_make(t)
    val stack = bufn_make(4 * e + 4)
    val actual = decompose(data, text, scope, cols, t, stack, e + 1, start, finish, 0)
    val () = bufn_free(stack)
in
    if actual = t then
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

(* The stack capacity is the table header's expansion bound (validated at load: 3 ..
   NORMALIZATION_WORK_LIMIT / 2); a value outside that range is no table. *)
fn expand_text{k,s,f:nat | s <= f; f <= k}{t:nat | t <= NORMALIZATION_EXPANDED_BOUND}(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f),
    scope: DecompositionScope,
    t: int(t)
):<1> NormalizationExpansion = let
    val header = normalization_header(data)
    val e = header.expansion
in
    if e < 0 then
        ExpansionRejected(NormHeader())
    else if e > NORMALIZATION_WORK_LIMIT then
        ExpansionRejected(NormHeader())
    else
        expand_sized(data, text, start, finish, scope, t, e)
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
