#include "data_font/private/font_text_internal.hats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/bidi/bidi_types.sats"

fun break_code(b: LineBreak): int =
    case+ b of
    | BreakForbidden() => 1
    | BreakOptional() => 3
    | BreakMandatory() => 5

fun fallback_flags{L:nat}(n: int(L)): BufN(L + 1) = let
    val flags = bufn_make(n + 1)
    val () = bufn_set(flags, n, 5)
in
    flags
end

(* A scalar start comes from the analysis; it is parsed once against the flag table and an
   out-of-range one is reported as false (the caller falls back to the no-break table). *)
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

fun fill{n,m,i,c:nat | i + m <= n} .<m>. (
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
            fill(left - 1, a, flags, i + 1)
        else
            false
    end

fun analyzed{L:nat}(assets: !NativeTextAssets, b: !Buf, n: int(L)): BufN(L + 1) =
    case+ native_text_analyze(assets, b, n, AutoLtr()) of
    | ~NativeAnalysisRejected(e) => fallback_flags(n)
    | ~NativeAnalysisAccepted(a) => let
            val flags = bufn_make(n + 1)
            val filled = fill(native_text_analysis_count(a), a, flags, 0)
            val () = bufn_set(flags, n, 5)
            val () = native_text_analysis_dispose(a)
        in
            if filled then
                flags
            else let
                val () = bufn_free(flags)
            in
                fallback_flags(n)
            end
        end

fun active_tables{b:bool}{L:nat}(
    state: !option_vt(FontTextSession, b),
    source: !Buf,
    n: int(L)
): BufN(L + 1) =
    case+ state of
    | None_vt() => fallback_flags(n)
    | Some_vt(session) => let
            val+ FontTextSession(assets, cache, p, f, m, spare) = session
        in
            analyzed(assets, source, n)
        end

(* A negative length is rejected visibly and answers the no-break table of an empty text, never a clamped length. *)
fun active{b:bool}(state: !option_vt(FontTextSession, b), source: !Buf, n: int): Buf = let
    val length = airlock_int(n)
in
    if length >= 0 then
        buf_index_close(active_tables(state, source, length))
    else let
        val () = println!("event=font_text_boundaries status=rejected reason=negative_length")
    in
        buf_index_close(fallback_flags(0))
    end
end

implement font_text_boundaries(f, b, n) = let
    val state = font_text_take(f)
    val flags = active(state, b, n)
    val () = font_text_put(f, state)
in
    flags
end

fun metrics_fallback{L:nat}(length: int(L)): WrapTablesOf(L) =
    WrapTables(fallback_flags(length), bufn_make(4 * length + 4))

fun cached_metrics{b:bool}{L:nat | L <= 536870910}(
    state: !option_vt(FontTextCache, b),
    length: int(L)
): WrapTablesOf(L) =
    case+ state of
    | None_vt() => metrics_fallback(length)
    | Some_vt(cache) => let
            val+ FontTextCache(key, layout, px, tail) = cache
        in
            font_span_wrap_tables(layout, length)
        end

(* The scan starts at i and stays inside the flag table: the byte at the source length is a mandatory break, so a table
   walk that reaches the end of the table without one is a broken analysis. *)
fun mandatory{m,i,c:nat | i + m <= c} .<m>. (
    left: int(m),
    flags: !BufN(c),
    i: int(i)
): [j:nat | i <= j; j <= i + m] int(j) =
    if left = 0 then
        i
    else if ieq(bufn_get(flags, i), 5) then
        i
    else
        mandatory(left - 1, flags, i + 1)

(* The segment end: the start and the room (source bytes past base) are parsed once; None when either lies outside. *)
fun segment_end{c:nat}(flags: !BufN(c), room: int, base: int): Option_vt(int) = let
    val i = airlock_int(iadd(base, 1))
    val r = airlock_int(room)
in
    if i >= 0 then (
        if i <= bufn_capacity(flags) then (
            if r >= 0 then let
                val avail = bufn_capacity(flags) - i
            in
                if r <= avail then
                    Some_vt(mandatory(r, flags, i))
                else
                    Some_vt(mandatory(avail, flags, i))
            end else
                None_vt()
        ) else
            None_vt()
    ) else
        None_vt()
end

(* Segment words 1..count land at base+1..base+count of the whole tables. *)
fun merge
    {m,i,b,c,d,e,g:nat | b + i + m <= c; 4 * (b + i + m) <= d; i + m <= e; 4 * (i + m) <= g}
    .<m>.
(
    left: int(m),
    flags: !BufN(c),
    advances: !BufN(d),
    local_flags: !BufN(e),
    local_advances: !BufN(g),
    base: int(b),
    total: int,
    i: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(flags, base + i, bufn_get(local_flags, i))
        val sum = g0int2int_int_llint(total) + g0int2int_int_llint(bufn_get32(local_advances, i))
        val () = bufn_set32(advances, base + i, airlock_i32(sum))
    in
        merge(left - 1, flags, advances, local_flags, local_advances, base, total, i + 1)
    end

(* The segment range is parsed once against all four tables; a range that does not fit is a broken segmentation (false). *)
fun merge_segment{c,d,e,g:nat}(
    flags: !BufN(c),
    advances: !BufN(d),
    local_flags: !BufN(e),
    local_advances: !BufN(g),
    base: int,
    finish: int
): bool = let
    val b = airlock_int(base)
    val fin = airlock_int(finish)
in
    if b >= 0 then (
        if b <= fin then (
            if fin < bufn_capacity(flags) then (
                if 4 * fin + 4 <= bufn_capacity(advances) then (
                    if fin - b + 1 <= bufn_capacity(local_flags) then (
                        if 4 * (fin - b) + 4 <= bufn_capacity(local_advances) then let
                            val () = merge(
                                fin - b,
                                flags,
                                advances,
                                local_flags,
                                local_advances,
                                b,
                                bufn_get32(advances, b),
                                1
                            )
                        in
                            true
                        end else
                            false
                    ) else
                        false
                ) else
                    false
            ) else
                false
        ) else
            false
    ) else
        false
end

fun segment_tables{L:nat | L <= 536870910}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    start: int,
    seg_len: int(L),
    options: FontSpanOptions
): WrapTablesOf(L) = let
    var segment = buf_make(imax(1, seg_len))
    val () = buf_append_at(segment, source, start, seg_len)
    val error = font_text_cache_prepare(cache, f, assets, segment, seg_len, options)
    val result = (
        case+ error of
        | ~None_vt() => cached_metrics(cache, seg_len)
        | ~Some_vt(e) => metrics_fallback(seg_len)
    ): WrapTablesOf(L)
    val () = buf_free(segment)
in
    result
end

fun merged_segment{c,d,L:nat}(
    flags: !BufN(c),
    advances: !BufN(d),
    part: WrapTablesOf(L),
    base: int,
    finish: int
): bool = let
    val+ ~WrapTables(lf, la) = part
    val merged = merge_segment(flags, advances, lf, la, base, finish)
    val () = bufn_free(lf)
    val () = bufn_free(la)
in
    merged
end

(* A segment of a source of at most WRAP_PREFIX_MAX_SOURCE_BYTES is shorter than that: a longer one is a broken segmentation (false). *)
fun segment_step{c,d:nat}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    flags: !BufN(c),
    advances: !BufN(d),
    base: int,
    finish: int,
    options: FontSpanOptions
): bool = let
    val seg_len = airlock_int(isub(finish, base))
in
    if seg_len >= 0 then (
        if seg_len <= 536870910 then
            merged_segment(
                flags,
                advances,
                segment_tables(f, assets, cache, source, base, seg_len, options),
                base,
                finish
            )
        else
            false
    ) else let
        val () = println!("event=font_text_wrap_metrics status=rejected reason=inverted_segment")
    in
        false
    end
end

(* left is the number of source bytes past base; a segment ends at a mandatory
   break, so the cursor advances by a proven positive step. False when a segment does not fit the tables. *)
fun segments{n,c,d:nat} .<n>. (
    left: int(n),
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    flags: !BufN(c),
    advances: !BufN(d),
    base: int,
    options: FontSpanOptions
): bool =
    if left = 0 then
        true
    else
        case+ segment_end(flags, isub(buf_len(source), base), base) of
        | ~None_vt() => let
                val () = println!(
                    "event=font_text_wrap_metrics status=rejected reason=segment_out_of_range"
                )
            in
                false
            end
        | ~Some_vt(finish) => let
                val merged =
                    segment_step(f, assets, cache, source, flags, advances, base, finish, options)
                val next = imax(iadd(base, 1), finish)
                val step = airlock_pos(isub(next, base))
            in
                if not(merged) then
                    false
                else if step < left then
                    segments(left - step, f, assets, cache, source, flags, advances, next, options)
                else
                    true
            end

fun split_result{L,c,d:nat | L + 1 <= c; 4 * L + 4 <= d}(
    ok: bool,
    flags: BufN(c),
    advances: BufN(d),
    length: int(L)
): WrapTablesOf(L) =
    if ok then
        WrapTables(flags, advances)
    else let
        val () = bufn_free(flags)
        val () = bufn_free(advances)
    in
        metrics_fallback(length)
    end

fun split_walk{c,d:nat}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    flags: !BufN(c),
    advances: !BufN(d),
    options: FontSpanOptions
): bool = let
    val total = airlock_int(buf_len(source))
in
    if total >= 0 then
        segments(total, f, assets, cache, source, flags, advances, 0, options)
    else let
        val () =
            println!("event=font_text_wrap_metrics status=rejected reason=negative_source_length")
    in
        false
    end
end

fun split_tables{L,c,d:nat | L + 1 <= c; 4 * L + 4 <= d}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    flags: BufN(c),
    advances: BufN(d),
    length: int(L),
    options: FontSpanOptions
): WrapTablesOf(L) = let
    val ok = split_walk(f, assets, cache, source, flags, advances, options)
in
    split_result(ok, flags, advances, length)
end

fun split_metrics{L:nat}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    length: int(L),
    options: FontSpanOptions
): WrapTablesOf(L) =
    split_tables(
        f,
        assets,
        cache,
        source,
        analyzed(assets, source, length),
        bufn_make(4 * length + 4),
        length,
        options
    )

fun metrics_result{L:nat | L <= 536870910}(
    error: Option_vt(FontSpanFailure),
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    b: !Buf,
    length: int(L),
    options: FontSpanOptions
): WrapTablesOf(L) =
    case+ error of
    | ~Some_vt(e) => (
            case+ e of
            | SpanParagraph() => split_metrics(f, assets, cache, b, length, options)
            | SpanAnalysis() => metrics_fallback(length)
            | SpanItems() => metrics_fallback(length)
            | SpanContext() => metrics_fallback(length)
            | SpanShaping() => metrics_fallback(length)
            | SpanCapacity() => metrics_fallback(length)
            | SpanOverflow() => metrics_fallback(length)
            | SpanMissing() => metrics_fallback(length)
            | SpanUnsupported() => metrics_fallback(length)
        )
    | ~None_vt() => cached_metrics(cache, length)

fun session_metrics{L:nat | L <= 536870910}(
    f: !Font,
    session: &FontTextSession >> FontTextSession,
    b: !Buf,
    length: int(L)
): WrapTablesOf(L) = let
    val+ @FontTextSession(assets, held, primary, fallback, m, spare) = session
    var cache: Option_vt(FontTextCache) = held
    val px = font_get_px(f)
    val options: FontSpanOptions = @{
        primary = primary,
        fallback = fallback,
        scale = @{xPpem = px, yPpem = px}
    }
    val error = font_text_cache_prepare(cache, f, assets, b, length, options)
    val result = metrics_result(error, f, assets, cache, b, length, options)
    val () = held := cache
    prval () = fold@(session)
in
    result
end

fun active_metrics{L:nat | L <= 536870910}(
    f: !Font,
    state: &Option_vt(FontTextSession) >> _,
    b: !Buf,
    length: int(L)
): WrapTablesOf(L) =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            metrics_fallback(length)
        end
    | @Some_vt(session) => let
            val result = session_metrics(f, session, b, length)
            prval () = fold@(state)
        in
            result
        end

(* The tables address at most WRAP_PREFIX_MAX_SOURCE_BYTES: a longer (or negative) source is refused. *)
implement font_text_wrap_metrics(f, b, length) = let
    val s = airlock_int(length)
in
    if s >= 0 then (
        if s <= 536870910 then let
            var state = font_text_take(f)
            val result = active_metrics(f, state, b, s)
            val () = font_text_put(f, state)
        in
            WrapMetricsReady(s, result)
        end else
            WrapMetricsRefused()
    ) else
        WrapMetricsRefused()
end
