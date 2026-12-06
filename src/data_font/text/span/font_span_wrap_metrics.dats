#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"

fun break_code(b: LineBreak): int =
    case+ b of
    | BreakForbidden() => 1
    | BreakOptional() => 3
    | BreakMandatory() => 5

(* A scalar start comes from the analysis (a natural number): inside 0..length it names a flag of the table, which holds
   exactly length + 1 bytes; any other is reported as false (the caller falls back). *)
fun flag_put{c,L:nat | L + 1 <= c}(
    flags: !BufN(c),
    length: int(L),
    at: [o:nat] int(o),
    code: int
): bool =
    if at <= length then let
        val () = bufn_set(flags, at, code)
    in
        true
    end else
        false

(* A tab end comes from a part (a plain int): parsed once, then it names an advance word of the table (length + 1
   words) or is reported as false. *)
fun advance_put{d,L:nat | 4 * L + 4 <= d; L <= 536870910}(
    advances: !BufN(d),
    length: int(L),
    at: int,
    value: int
): bool = let
    val s = airlock_int(at)
in
    if s >= 0 then (
        if s <= length then let
            val () = bufn_set32(advances, s, value)
        in
            true
        end else
            false
    ) else
        false
end

(* The scalars in logical order, counted down: the scalar read is count - left. *)
fun flags_fill{n,m,c,L:nat | m <= n; L + 1 <= c} .<m>. (
    left: int(m),
    a: !NativeTextAnalysisOf(n),
    count: int(n),
    flags: !BufN(c),
    length: int(L)
): bool =
    if left = 0 then
        true
    else let
        val i = count - left
        val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
        val ok =
            if native_text_analysis_grapheme_at(a, i) then
                flag_put(
                    flags,
                    length,
                    scalar_start_at(text, i),
                    break_code(native_text_analysis_break(a, i))
                )
            else
                true
    in
        if ok then
            flags_fill(left - 1, a, count, flags, length)
        else
            false
    end

(* The parts in logical order, counted down: the part read is count - left. *)
fun parts_fill
    {m,n,c,d,L:nat | m <= n; L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d; L <= 536870910}
    .<m>.
(
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    count: int(n),
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L)
): bool =
    if left = 0 then
        true
    else let
        val i = count - left
        val part = font_span_part_at(layout, i)
        val+ FontSpanLayout(a, items, runs, parts, order, total, width, direction) = layout
        val ok =
            case+ part.kind of
            | SpanTextPart() => let
                    val () = font_span_runs_advances(runs, i, flags, advances, length)
                in
                    true
                end
            | SpanTabPart() => advance_put(advances, length, part.sourceEnd, part.width)
            | SpanLineEndPart() => true
            | SpanSkipPart() => true
    in
        if ok then
            parts_fill(left - 1, layout, count, flags, advances, length)
        else
            false
    end

(* The prefix sums of the advance words 1 .. L, counted down: the word read is L + 1 - left. *)
fun prefix_fill{n,i,d,L:nat | 4 * L + 4 <= d; i + n <= L + 1; L <= 536870910} .<n>. (
    left: int(n),
    advances: !BufN(d),
    i: int(i),
    length: int(L),
    total: llint
): void =
    if left = 0 then
        ()
    else let
        val next = total + g0int2int_int_llint(bufn_get32(advances, i))
        val () = bufn_set32(advances, i, airlock_i32(next))
    in
        prefix_fill(left - 1, advances, i + 1, length, next)
    end

(* An analysis whose indices do not fit the tables is a broken layout: no break opportunities and zero advances. *)
fun unbroken{L,c,d:nat | L <= 536870910}(
    flags: BufN(c),
    advances: BufN(d),
    length: int(L)
): WrapTablesOf(L) = let
    val () = bufn_free(flags)
    val () = bufn_free(advances)
    val plain = bufn_make(length + 1)
    val zero = bufn_make(4 * length + 4)
    val () = bufn_set(plain, length, 5)
in
    WrapTables(plain, zero)
end

implement font_span_wrap_tables{n,L}(layout, length) = let
    val flags = bufn_make(length + 1)
    val advances = bufn_make(4 * length + 4)
    val+ FontSpanLayout(a, items, runs, parts, order, count, width, direction) = layout
    val scalars = native_text_analysis_count(a)
    val scanned = flags_fill(scalars, a, scalars, flags, length)
    val ended =
        if scanned then
            flag_put(flags, length, length, 5)
        else
            false
    val ok =
        if ended then
            parts_fill(count, layout, count, flags, advances, length)
        else
            false
in
    if ok then let
        val () = prefix_fill(length, advances, 1, length, 0LL)
    in
        WrapTables(flags, advances)
    end else
        unbroken(flags, advances, length)
end

implement font_span_wrap_metrics(layout, length) = let
    val s = airlock_int(length)
in
    if s >= 0 then (
        if s <= 536870910 then
            WrapMetricsReady(s, font_span_wrap_tables(layout, s))
        else
            WrapMetricsRefused()
    ) else
        WrapMetricsRefused()
end
