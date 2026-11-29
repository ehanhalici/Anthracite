#include "data_font/text/span/font_span_internal.hats"

fun break_code(b: LineBreak): int =
    case+ b of
    | BreakForbidden() => 1
    | BreakOptional() => 3
    | BreakMandatory() => 5

(* A scalar start or a tab end comes from the analysis; each is parsed once against the
   buffer it indexes, and an out-of-range one is reported as false (the caller falls back). *)
fun flag_put{c:nat}(flags: !BufN(c), at: int, code: int): bool = let
    val s = airlock_int(at)
in
    if s >= 0 then (
        if s < bufn_capacity(flags) then let
            val () = bufn_set(flags, s, code)
        in
            true
        end else
            false
    ) else
        false
end

fun advance_put{d:nat}(advances: !BufN(d), at: int, value: int): bool = let
    val s = airlock_int(at)
in
    if s >= 0 then (
        if 4 * s + 4 <= bufn_capacity(advances) then let
            val () = bufn_set32(advances, s, value)
        in
            true
        end else
            false
    ) else
        false
end

fun flags_fill{n,m,i,c:nat | i + m <= n} .<m>. (
    left: int(m),
    a: !NativeTextAnalysisOf(n),
    flags: !BufN(c),
    i: int(i)
): bool =
    if left = 0 then
        true
    else let
        val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
        val ok =
            if native_text_analysis_grapheme_at(a, i) then
                flag_put(
                    flags,
                    scalar_start_at(text, i),
                    break_code(native_text_analysis_break(a, i))
                )
            else
                true
    in
        if ok then
            flags_fill(left - 1, a, flags, i + 1)
        else
            false
    end

fun parts_fill{m,n,i,c,d,L:nat | i + m <= n; L + 1 <= c; 4 * L + 4 <= d} .<m>. (
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    flags: !BufN(c),
    advances: !BufN(d),
    i: int(i),
    length: int(L)
): bool =
    if left = 0 then
        true
    else let
        val part = font_span_part_at(layout, i)
        val+ FontSpanLayout(a, items, runs, parts, order, count, width, direction) = layout
        val ok =
            case+ part.kind of
            | SpanTextPart() => let
                    val () = font_span_runs_advances(runs, i, flags, advances, length)
                in
                    true
                end
            | SpanTabPart() => advance_put(advances, part.sourceEnd, part.width)
            | SpanLineEndPart() => true
            | SpanSkipPart() => true
    in
        if ok then
            parts_fill(left - 1, layout, flags, advances, i + 1, length)
        else
            false
    end

fun prefix_fill{n,i,d,L:nat | 4 * L + 4 <= d; i + n <= L + 1} .<n>. (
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
fun unbroken{L,c,d:nat}(flags: BufN(c), advances: BufN(d), length: int(L)): WrapTablesOf(L) = let
    val () = bufn_free(flags)
    val () = bufn_free(advances)
    val plain = bufn_make(length + 1)
    val zero = bufn_make(4 * length + 4)
    val () = bufn_set(plain, length, 5)
in
    WrapTables(plain, zero)
end

fun finished{L,c,d:nat | L + 1 <= c; 4 * L + 4 <= d}(
    flags: BufN(c),
    advances: BufN(d),
    length: int(L),
    ok: bool
): WrapTablesOf(L) =
    if ok then let
        val () = prefix_fill(length, advances, 1, length, 0LL)
    in
        WrapTables(flags, advances)
    end else
        unbroken(flags, advances, length)

implement font_span_wrap_tables{n,L}(layout, length) = let
    val flags = bufn_make(length + 1)
    val advances = bufn_make(4 * length + 4)
    val+ FontSpanLayout(a, items, runs, parts, order, count, width, direction) = layout
    val scanned = flags_fill(native_text_analysis_count(a), a, flags, 0)
    val ended =
        if scanned then
            flag_put(flags, length, 5)
        else
            false
    val ok =
        if ended then
            parts_fill(count, layout, flags, advances, 0, length)
        else
            false
in
    finished(flags, advances, length, ok)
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
