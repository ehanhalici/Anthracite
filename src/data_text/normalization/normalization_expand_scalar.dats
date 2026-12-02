#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_expand.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_data.sats"

(* The steps one scalar's expansion may take: every row of a loaded table has a depth d and a
   compatibility length L within the header's bounds, and the header keeps depth * expansion
   below NORMALIZATION_WORK_LIMIT, so an expansion tree (at most 1 + L * d nodes) never needs
   more. A walk that would is rejected (the table is not the one validated). *)
#define NORMALIZATION_EXPAND_BUDGET 268435457

implement normalization_expansion_action(kind, scope, hangul_count) =
    if hangul_count > 0 then
        ExpandHangul()
    else
        case+ kind of
        | NoMapping() => EmitScalar()
        | CanonicalMapping() => ExpandMapping()
        | CompatibilityMapping() => (
                case+ scope of
                | CanonicalScope() => EmitScalar()
                | CompatibilityScope() => ExpandMapping()
            )

(* One step of the expansion: the stack depth left (p <= sw) and the output index (o <= t); a
   stack depth of ~1 is the rejection (the stack, the mapping table or the output columns were
   exceeded). A flat pair: no allocation per step. *)
typedef ExpandStep(sw:int,t:int) = [p,o:int | ~1 <= p; p <= sw; 0 <= o; o <= t] @(int(p), int(o))

(* One output record: the output index is below t, so its three column words are proven. *)
fn emit{t,o:nat | o < t; t <= NORMALIZATION_EXPANDED_BOUND}(
    cp: int,
    span: SourceSpan,
    cols: !ScalarCols(t),
    output: int(o)
): [r:nat | r <= t] int(r) = let
    val+ ScalarCols(values, starts, ends) = cols
    val () = bufn_set32(values, output, cp)
    val () = bufn_set32(starts, output, span.start)
    val () = bufn_set32(ends, output, span.finish)
in
    output + 1
end

fn emit_step{sw:nat}{t,p,o:nat | p <= sw; o <= t; t <= NORMALIZATION_EXPANDED_BOUND}(
    cp: int,
    span: SourceSpan,
    cols: !ScalarCols(t),
    t: int(t),
    p: int(p),
    output: int(o)
): ExpandStep(sw, t) =
    if output < t then let
        val next = emit(cp, span, cols, output)
    in
        @(p, next)
    end else
        @(~1, output)

(* The entry's n mapping words go onto the stack above q (the last word first). *)
fn push_span
    {t:nat}
    {c,sw,q,o:nat | 4 * sw <= c; sw <= NORMALIZATION_WORK_BOUND + 1; q <= sw; o <= t}
(
    data: !NormalizationData,
    stack: !BufN(c),
    sw: int(sw),
    q: int(q),
    entry: NormalizationEntry,
    output: int(o)
): ExpandStep(sw, t) = let
    val n = entry.count
in
    if n < 0 then
        @(~1, output)
    else if n > sw - q then
        @(~1, output)
    else if normalization_push_mapping(data, stack, sw, q, n, entry.offset) then
        @(q + n, output)
    else
        @(~1, output)
end

fn push_hangul
    {t:nat}
    {c,sw,q,o:nat | 4 * sw <= c; sw <= NORMALIZATION_WORK_BOUND + 1; q <= sw; o <= t}
(stack: !BufN(c), sw: int(sw), q: int(q), parts: HangulParts, output: int(o)): ExpandStep(sw, t) =
    if parts.count = 3 then (
        if q + 3 <= sw then let
            val () = bufn_set32(stack, q, parts.third)
            val () = bufn_set32(stack, q + 1, parts.second)
            val () = bufn_set32(stack, q + 2, parts.first)
        in
            @(q + 3, output)
        end else
            @(~1, output)
    ) else if parts.count = 2 then (
        if q + 2 <= sw then let
            val () = bufn_set32(stack, q, parts.second)
            val () = bufn_set32(stack, q + 1, parts.first)
        in
            @(q + 2, output)
        end else
            @(~1, output)
    ) else
        @(~1, output)

fn expand_one
    {t,c,sw,p,o:nat |
        4 * sw <= c;
        sw <= NORMALIZATION_WORK_BOUND + 1;
        1 <= p;
        p <= sw;
        o <= t;
        t <= NORMALIZATION_EXPANDED_BOUND
    }
(
    data: !NormalizationData,
    scope: DecompositionScope,
    span: SourceSpan,
    cols: !ScalarCols(t),
    t: int(t),
    stack: !BufN(c),
    sw: int(sw),
    p: int(p),
    output: int(o)
): ExpandStep(sw, t) = let
    val cp = bufn_get32(stack, p - 1)
    val parts = normalization_hangul_parts_of(cp)
    val entry = normalization_entry_of(data, cp)
in
    case+ normalization_expansion_action(entry.kind, scope, parts.count) of
    | EmitScalar() => emit_step{sw}(cp, span, cols, t, p - 1, output)
    | ExpandHangul() => push_hangul{t}(stack, sw, p - 1, parts, output)
    | ExpandMapping() => push_span{t}(data, stack, sw, p - 1, entry, output)
end

(* The walk descends on its work budget; an exhausted budget is the typed rejection ~1, never
   the output index reached so far. *)
fun expand
    {b:nat}
    {t,c,sw,p,o:nat |
        4 * sw <= c;
        sw <= NORMALIZATION_WORK_BOUND + 1;
        p <= sw;
        o <= t;
        t <= NORMALIZATION_EXPANDED_BOUND
    }
    .<b>.
(
    budget: Budget(b),
    data: !NormalizationData,
    scope: DecompositionScope,
    span: SourceSpan,
    cols: !ScalarCols(t),
    t: int(t),
    stack: !BufN(c),
    sw: int(sw),
    p: int(p),
    output: int(o)
): [r:int | ~1 <= r; r <= t] int(r) =
    if p = 0 then
        output
    (* An exhausted budget rejects the walk (~1); the caller rejects the text. *)
    else if budget_left(budget) = 0 then
        ~1
    else let
        val @(q, next) = expand_one(data, scope, span, cols, t, stack, sw, p, output)
    in
        if q < 0 then
            ~1
        else
            expand(budget_spend(budget), data, scope, span, cols, t, stack, sw, q, next)
    end

implement normalization_expand_scalar(data, scope, cp, span, cols, t, stack, sw, output) = let
    val () = bufn_set32(stack, 0, cp)
in
    expand(
        budget_make(NORMALIZATION_EXPAND_BUDGET),
        data,
        scope,
        span,
        cols,
        t,
        stack,
        sw,
        1,
        output
    )
end
