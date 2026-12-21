#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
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
        | CompatibilityMapping() =>
            case+ scope of
            | CanonicalScope() => EmitScalar()
            | CompatibilityScope() => ExpandMapping()

(* One step of the expansion: the stack depth left (p <= sw) and the output index (o <= t); a
   stack depth of ~1 is the rejection (the stack, the mapping table or the output columns were
   exceeded). A flat pair: no allocation per step. *)
typedef ExpandStep(sw:int,t:int) = [p,o:int | ~1 <= p; p <= sw; 0 <= o; o <= t] @(int(p), int(o))

(* The scalar is written at output when the text has room for it. *)
fn emit_step{sw:nat}{t,p,o:nat | p <= sw; o <= t}(
    cp: UnicodeScalar,
    span: SourceSpan,
    text: !ScalarTextOf(t),
    p: int(p),
    output: int(o)
):<!wrt> ExpandStep(sw, t) =
    if output < scalar_count(text) then let
        val () = scalar_put_at(text, output, cp, span.start, span.finish)
    in
        @(p, output + 1)
    end else
        @(~1, output)

(* The entry's n mapping words go onto the stack above q (the last word first). *)
fn push_span
    {t:nat}
    {m:nat}
    {sw,q,o:nat | sw <= NORMALIZATION_WORK_BOUND + 1; q <= sw; o <= t}
    {ls:addr}
(
    data: !NormalizationDataOf(m),
    stack: !arrayptr(UnicodeScalar, ls, sw),
    sw: int(sw),
    q: int(q),
    entry: NormalizationEntryOf(m),
    output: int(o)
):<!wrt> ExpandStep(sw, t) = let
    val n = entry.count
    val offset = entry.offset
in
    if n > sw - q then
        @(~1, output)
    else let
        val () = normalization_push_mapping(data, stack, sw, q, n, offset)
    in
        @(q + n, output)
    end
end

fn stack_put{sw,q:nat | q < sw}{ls:addr}(
    stack: !arrayptr(UnicodeScalar, ls, sw),
    q: int(q),
    cp: UnicodeScalar
):<!wrt> void = arrayptr_set_at<UnicodeScalar>(stack, g1int2uint_int_size(q), cp)

fn push_hangul{t:nat}{sw,q,o:nat | sw <= NORMALIZATION_WORK_BOUND + 1; q <= sw; o <= t}{ls:addr}(
    stack: !arrayptr(UnicodeScalar, ls, sw),
    sw: int(sw),
    q: int(q),
    parts: HangulParts,
    output: int(o)
):<!wrt> ExpandStep(sw, t) =
    if parts.count = 3 then (
        if q + 3 <= sw then let
            val () = stack_put(stack, q, parts.third)
            val () = stack_put(stack, q + 1, parts.second)
            val () = stack_put(stack, q + 2, parts.first)
        in
            @(q + 3, output)
        end else
            @(~1, output)
    ) else if parts.count <> 2 then
        @(~1, output)
    else if q + 2 <= sw then let
        val () = stack_put(stack, q, parts.second)
        val () = stack_put(stack, q + 1, parts.first)
    in
        @(q + 2, output)
    end else
        @(~1, output)

fn expand_one
    {m:nat}
    {t,sw,p,o:nat | sw <= NORMALIZATION_WORK_BOUND + 1; 1 <= p; p <= sw; o <= t}
    {ls:addr}
(
    data: !NormalizationDataOf(m),
    scope: DecompositionScope,
    span: SourceSpan,
    text: !ScalarTextOf(t),
    stack: !arrayptr(UnicodeScalar, ls, sw),
    sw: int(sw),
    p: int(p),
    output: int(o)
):<1> ExpandStep(sw, t) = let
    val cp = arrayptr_get_at<UnicodeScalar>(stack, g1int2uint_int_size(p - 1))
    val parts = normalization_hangul_parts_of(cp)
    val entry = normalization_entry_of{m}(data, cp)
in
    case+ normalization_expansion_action(entry.kind, scope, parts.count) of
    | EmitScalar() => emit_step{sw}(cp, span, text, p - 1, output)
    | ExpandHangul() => push_hangul{t}(stack, sw, p - 1, parts, output)
    | ExpandMapping() => push_span{t}{m}(data, stack, sw, p - 1, entry, output)
end

(* The walk descends on its work budget; an exhausted budget is the typed rejection ~1, never
   the output index reached so far. *)
fun expand
    {b:nat}
    {m,t,sw,p,o:nat | sw <= NORMALIZATION_WORK_BOUND + 1; p <= sw; o <= t}
    {ls:addr}
    .<b>.
(
    budget: Budget(b),
    data: !NormalizationDataOf(m),
    scope: DecompositionScope,
    span: SourceSpan,
    text: !ScalarTextOf(t),
    stack: !arrayptr(UnicodeScalar, ls, sw),
    sw: int(sw),
    p: int(p),
    output: int(o)
):<1> [r:int | ~1 <= r; r <= t] int(r) =
    if p = 0 then
        output
    (* An exhausted budget rejects the walk (~1); the caller rejects the text. *)
    else if budget_left(budget) = 0 then
        ~1
    else let
        val @(q, next) = expand_one(data, scope, span, text, stack, sw, p, output)
    in
        if q < 0 then
            ~1
        else
            expand(budget_spend(budget), data, scope, span, text, stack, sw, q, next)
    end

implement normalization_expand_scalar(data, scope, cp, span, text, stack, sw, output) = let
    val () = stack_put(stack, 0, cp)
in
    expand(budget_make(NORMALIZATION_EXPAND_BUDGET), data, scope, span, text, stack, sw, 1, output)
end
