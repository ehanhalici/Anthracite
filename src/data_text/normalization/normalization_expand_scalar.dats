#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_expand.sats"
staload "data_text/normalization/normalization_data.sats"

(* A negative output index is the explicit rejection: the expansion exceeded its
   stack, its fuel or the output columns; the caller rejects the whole text. *)
fun expand_exhausted(): [r:int | r >= ~1] int(r) = ~1

implement normalization_expansion_action(kind, scope, hangul_count) =
    if igt(hangul_count, 0) then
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

fun emit_overflow(): int = ~1

fun stack_overflow(output: int): @(int(0), int) = @(0, ~1)

(* One output record: a single bound check on the output index covers its three
   column words. *)
fun emit{t:nat}(cp: int, span: SourceSpan, cols: !ScalarCols(t), t: int(t), output: int): int = let
    val k = airlock_int(output)
    val+ ScalarCols(values, starts, ends) = cols
in
    if k >= 0 then (
        if k < t then let
            val () = bufn_set32(values, k, cp)
            val () = bufn_set32(starts, k, span.start)
            val () = bufn_set32(ends, k, span.finish)
        in
            iadd(output, 1)
        end else
            emit_overflow()
    ) else
        emit_overflow()
end

fun push_span{c,sw,q:nat | 4 * sw <= c; q <= sw}(
    data: !NormalizationData,
    stack: !BufN(c),
    sw: int(sw),
    q: int(q),
    row: NormalizationRow,
    output: int
): [r:nat | r <= sw] @(int(r), int) = let
    val n = airlock_int(row.count)
in
    if n < 0 then
        stack_overflow(output)
    else if q + n <= sw then (
        if normalization_push_mapping(data, stack, sw, q, n, row.offset) then
            @(q + n, output)
        else
            stack_overflow(output)
    ) else
        stack_overflow(output)
end

fun push_hangul{c,sw,q:nat | 4 * sw <= c; q <= sw}(
    stack: !BufN(c),
    sw: int(sw),
    q: int(q),
    parts: HangulParts,
    output: int
): [r:nat | r <= sw] @(int(r), int) = let
    val n = airlock_int(parts.count)
in
    if n = 3 then (
        if q + 3 <= sw then let
            val () = bufn_set32(stack, q, parts.third)
            val () = bufn_set32(stack, q + 1, parts.second)
            val () = bufn_set32(stack, q + 2, parts.first)
        in
            @(q + 3, output)
        end else
            stack_overflow(output)
    ) else if n = 2 then (
        if q + 2 <= sw then let
            val () = bufn_set32(stack, q, parts.second)
            val () = bufn_set32(stack, q + 1, parts.first)
        in
            @(q + 2, output)
        end else
            stack_overflow(output)
    ) else
        stack_overflow(output)
end

fun expand_one{t,c,sw,p:nat | 4 * sw <= c; 1 <= p; p <= sw}(
    data: !NormalizationData,
    scope: DecompositionScope,
    span: SourceSpan,
    cols: !ScalarCols(t),
    t: int(t),
    stack: !BufN(c),
    sw: int(sw),
    p: int(p),
    output: int
): [r:nat | r <= sw] @(int(r), int) = let
    val cp = bufn_get32(stack, p - 1)
    val parts = normalization_hangul_parts(cp)
    val row = normalization_info(data, cp)
in
    case+ normalization_expansion_action(row.kind, scope, parts.count) of
    | EmitScalar() => @(p - 1, emit(cp, span, cols, t, output))
    | ExpandHangul() => push_hangul(stack, sw, p - 1, parts, output)
    | ExpandMapping() => push_span(data, stack, sw, p - 1, row, output)
end

fun expand{f:nat}{t,c,sw,p:nat | 4 * sw <= c; p <= sw} .<f>. (
    fuel: int(f),
    data: !NormalizationData,
    scope: DecompositionScope,
    span: SourceSpan,
    cols: !ScalarCols(t),
    t: int(t),
    stack: !BufN(c),
    sw: int(sw),
    p: int(p),
    output: int
): int =
    if p = 0 then
        output
    else if fuel = 0 then
        expand_exhausted()
    else let
        val @(q, next) = expand_one(data, scope, span, cols, t, stack, sw, p, output)
    in
        expand(fuel - 1, data, scope, span, cols, t, stack, sw, q, next)
    end

implement normalization_expand_scalar(data, scope, cp, span, cols, t, stack, sw, output) = let
    val h = normalization_header(data)
    val fuel = iadd(imul(h.depth, h.expansion), 1)
    val () = bufn_set32(stack, 0, cp)
    val steps = airlock_int(fuel)
in
    if steps < 0 then
        expand_exhausted()
    else let
        val next = airlock_int(expand(steps, data, scope, span, cols, t, stack, sw, 1, output))
    in
        if next >= 0 then next else expand_exhausted()
    end
end
