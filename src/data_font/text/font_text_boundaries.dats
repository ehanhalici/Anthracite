#include "data_font/private/font_text_internal.hats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/bidi/bidi_types.sats"
staload "foundation/arith.sats"
#include "foundation/arith_strict.hats"
#include "foundation/saturating.hats"

fn break_code(b: LineBreak):<> [k:pos | k <= 5] int(k) =
    case+ b of
    | BreakForbidden() => 1
    | BreakOptional() => 3
    | BreakMandatory() => 5

fn fallback_flags{L:nat | L <= SZ_MAX}(n: int(L)):<1> BufN(L + 1) = let
    val flags = bufn_make(n + 1)
    val () = bufn_set(flags, n, 5)
in
    flags
end

(* A scalar start comes from the analysis (a natural); a start past the flag table (its L + 1 flags, by its type)
   is reported as false (the caller falls back to the no-break table). *)
fn flag_put{L,a:nat}(
    flags: !BufN(L + 1),
    length: int(L),
    at: int(a),
    code: natLt(256)
):<!wrt> bool =
    if at <= length then let
        val () = bufn_set(flags, at, code)
    in
        true
    end else
        false

(* left counts the scalars still to visit; the scalar at hand is total - left, so no index is incremented. *)
fun fill{n,m,L:nat | m <= n} .<m>. (
    left: int(m),
    a: !NativeTextAnalysisOf(n),
    flags: !BufN(L + 1),
    length: int(L),
    total: int(n)
):<1> bool =
    if left = 0 then
        true
    else let
        val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
        val i = arith_sub(total, left)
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
            fill(arith_sub(left, 1), a, flags, length, total)
        else
            false
    end

fn analyzed{L:nat | L <= SZ_MAX}(assets: !NativeTextAssets, b: !Buf, n: int(L)):<1> BufN(L + 1) =
    case+ native_text_analyze(assets, b, n, AutoLtr()) of
    | ~NativeAnalysisRejected(e) => fallback_flags(n)
    | ~NativeAnalysisAccepted(a) => let
            val flags = bufn_make(n + 1)
            val count = native_text_analysis_count(a)
            val filled = fill(count, a, flags, n, count)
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

fn active_tables{b:bool}{L:nat | L <= SZ_MAX}(
    state: !option_vt(FontTextSession, b),
    source: !Buf,
    n: int(L)
):<1> BufN(L + 1) =
    case+ state of
    | None_vt() => fallback_flags(n)
    | Some_vt(session) => let
            val+ FontTextSession(assets, cache, p, f, m, spare) = session
        in
            analyzed(assets, source, n)
        end

(* A rejected length answers the no-break table of an empty text, never a clamped length. *)
fn rejected(reason: string):<1> Buf = let
    val () = println!("event=font_text_boundaries status=rejected reason=", reason)
in
    buf_index_close(fallback_flags(0))
end

(* A negative length is rejected visibly. A length past SZ_MAX is no length of a Buf (at most SZ_MAX
   bytes) and is rejected the same way. *)
fn active{b:bool}{n:int}(
    state: !option_vt(FontTextSession, b),
    source: !Buf,
    length: int(n)
):<1> Buf =
    if length < 0 then
        rejected("negative_length")
    else if length > SZ_MAX_VALUE then
        rejected("length_past_size")
    else
        buf_index_close(active_tables(state, source, length))

implement font_text_boundaries(f, b, n) = let
    val state = font_text_take(f)
    val flags = active(state, b, n)
    val () = font_text_put(f, state)
in
    flags
end

fn metrics_fallback{L:nat | L <= 536870910}(length: int(L)):<1> WrapTablesOf(L) =
    WrapTables(fallback_flags(length), bufn_make(arith_add(arith_mul(4, length), 4)))

fn cached_metrics{b:bool}{L:nat | L <= 536870910}(
    state: !option_vt(FontTextCache, b),
    length: int(L)
):<1> WrapTablesOf(L) =
    case+ state of
    | None_vt() => metrics_fallback(length)
    | Some_vt(cache) => let
            val+ FontTextCache(key, layout, px, tail) = cache
        in
            font_span_wrap_tables(layout, length)
        end

(* The scan starts at i and stays inside the flag table: the byte at the source length is a mandatory break, so a table
   walk that reaches the end of the table without one is a broken analysis. *)
fun mandatory{m,i,c:nat | i + m <= c; c <= 536870911} .<m>. (
    left: int(m),
    flags: !BufN(c),
    i: int(i)
):<1> [j:nat | i <= j; j <= i + m] int(j) =
    if left = 0 then
        i
    else if bufn_get(flags, i) = 5 then
        i
    else
        mandatory(arith_sub(left, 1), flags, arith_add(i, 1))

(* The end of the segment that starts at base: a flat record (no box per segment). When the scan starts inside the
   table, ended is true and at is the position of the first mandatory break past base (at least base + 1), or the end of
   the source when it holds none (base + r, r the bytes past base); else ended is false. *)
typedef SegmentEnd(b:int,r:int) = [e:bool][j:int | ~e || (b + 1 <= j && j <= b + r)] @{
    ended = bool(e),
    at = int(j)
}

(* room is the number of source bytes past base; the scan covers the flags of those before the source's end, and at
   most what the table still holds (its L + 1 flags, by its type). *)
fn segment_end{L,b:nat; r:pos | L <= 536870910; b + r <= SZ_MAX}(
    flags: !BufN(L + 1),
    length: int(L),
    room: int(r),
    base: int(b)
):<1> SegmentEnd(b, r) = let
    val i = arith_add(base, 1)
    val flagged = arith_add(length, 1)
in
    if i <= flagged then let
        val avail = arith_sub(flagged, i)
    in
        if room <= avail then let
            val j = mandatory(arith_sub(room, 1), flags, i)
        in
            @{ended = true, at = j}
        end else let
            val j = mandatory(avail, flags, i)
        in
            @{ended = true, at = j}
        end
    end else
        @{ended = false, at = 0}
end

(* Segment words 1..count land at base+1..base+count of the whole tables. *)
fun merge
    {m,i,b,c,d,e,g:nat |
        b + i + m <= c;
        4 * (b + i + m) <= d;
        i + m <= e;
        4 * (i + m) <= g;
        c <= 536870911
    }
    {t:int | I32_MIN <= t; t <= I32_MAX}
    .<m>.
(
    left: int(m),
    flags: !BufN(c),
    advances: !BufN(d),
    local_flags: !BufN(e),
    local_advances: !BufN(g),
    base: int(b),
    total: int(t),
    i: int(i)
):<1> void =
    if left = 0 then
        ()
    else let
        val at = arith_add(base, i)
        val () = bufn_set(flags, at, bufn_get(local_flags, i))
        (* clamp: a sum past the int range stops at its end (saturating.hats) *)
        val () = bufn_set32(advances, at, saturating_sum(total, bufn_get32(local_advances, i)))
    in
        merge(
            arith_sub(left, 1),
            flags,
            advances,
            local_flags,
            local_advances,
            base,
            total,
            arith_add(i, 1)
        )
    end

(* The segment [base, finish) must lie inside the whole tables of a source of L bytes: L + 1 flags and
   4 * L + 4 advance bytes (their type), so both hold it exactly when finish <= L; a range that does not fit is a
   broken segmentation (false). The local tables are the segment's own, of its length (their type). *)
fn merge_segment{L,e,g,b,j:nat | b < j; L <= 536870910; j - b + 1 <= e; 4 * (j - b) + 4 <= g}(
    flags: !BufN(L + 1),
    advances: !BufN(4 * L + 4),
    local_flags: !BufN(e),
    local_advances: !BufN(g),
    base: int(b),
    finish: int(j),
    length: int(L)
):<1> bool =
    if finish > length then
        false
    else let
        val span = arith_sub(finish, base)
        val () = merge(
            span,
            flags,
            advances,
            local_flags,
            local_advances,
            base,
            bufn_get32(advances, base),
            1
        )
    in
        true
    end

(* The segment's bytes lie inside the source: the range is the walk's (segment_end). *)
fn segment_tables{m:nat | m <= SZ_MAX}{L,s:nat | L <= 536870910; s + L <= m}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !BufN(m),
    start: int(s),
    seg_len: int(L),
    options: FontSpanOptions
):<1> WrapTablesOf(L) = let
    var segment: Buf = buf_make(max(1, seg_len))
    val () = buf_append_range(segment, source, start, seg_len)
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

fn merged_segment{T,b,j:nat | b < j; T <= 536870910}{L:nat | L == j - b}(
    flags: !BufN(T + 1),
    advances: !BufN(4 * T + 4),
    part: WrapTablesOf(L),
    base: int(b),
    finish: int(j),
    length: int(T)
):<1> bool = let
    val+ ~WrapTables(lf, la) = part
    val merged = merge_segment(flags, advances, lf, la, base, finish, length)
    val () = bufn_free(lf)
    val () = bufn_free(la)
in
    merged
end

(* A segment of a source of at most WRAP_PREFIX_MAX_SOURCE_BYTES is shorter than that: a longer one is a broken segmentation (false).
   The segment ends past its start (the scan starts at base + 1), so its length is positive. *)
fn segment_step{m:nat | m <= SZ_MAX}{T,b,j:nat | b < j; j <= m; T <= 536870910}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !BufN(m),
    flags: !BufN(T + 1),
    advances: !BufN(4 * T + 4),
    length: int(T),
    base: int(b),
    finish: int(j),
    options: FontSpanOptions
):<1> bool = let
    val seg_len = arith_sub(finish, base)
in
    if seg_len <= 536870910 then
        merged_segment(
            flags,
            advances,
            segment_tables(f, assets, cache, source, base, seg_len, options),
            base,
            finish,
            length
        )
    else
        false
end

(* left is the number of source bytes past the cursor, which stands at total - left; a segment ends at a mandatory
   break past the cursor, so the cursor advances by a proven positive step. False when a segment does not fit the tables. *)
fun segments{m:nat | m <= SZ_MAX}{T,n,L:nat | n <= T; T <= m; L <= 536870910} .<n>. (
    total: int(T),
    left: int(n),
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !BufN(m),
    flags: !BufN(L + 1),
    advances: !BufN(4 * L + 4),
    length: int(L),
    options: FontSpanOptions
):<1> bool =
    if left = 0 then
        true
    else let
        val base = arith_sub(total, left)
    in
        case+ segment_end(flags, length, left, base) of
        | @{ended = false, at = _} => let
                val () = println!(
                    "event=font_text_wrap_metrics status=rejected reason=segment_out_of_range"
                )
            in
                false
            end
        | @{ended = true, at = finish} => let
                val merged = segment_step(
                    f,
                    assets,
                    cache,
                    source,
                    flags,
                    advances,
                    length,
                    base,
                    finish,
                    options
                )
                val step = arith_sub(finish, base)
            in
                if not(merged) then
                    false
                else if step < left then
                    segments(
                        total,
                        arith_sub(left, step),
                        f,
                        assets,
                        cache,
                        source,
                        flags,
                        advances,
                        length,
                        options
                    )
                else
                    true
            end
    end

fn split_walk{L:nat | L <= 536870910}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    flags: !BufN(L + 1),
    advances: !BufN(4 * L + 4),
    length: int(L),
    options: FontSpanOptions
):<1> bool = let
    val () = buf_index_borrow(source)
    val total = bufn_len(source)
    val whole = segments(total, total, f, assets, cache, source, flags, advances, length, options)
    val () = buf_unindex_borrow(source)
in
    whole
end

(* The walk's outcome as a nullary datatype: the result is built from it, not from a flag parameter. *)
datatype SplitWalk =
      SplitWhole
    | SplitBroken

fn split_result{L,c,d:nat | L + 1 <= c; 4 * L + 4 <= d; L <= 536870910}(
    walk: SplitWalk,
    flags: BufN(c),
    advances: BufN(d),
    length: int(L)
):<1> WrapTablesOf(L) =
    case+ walk of
    | SplitWhole() => WrapTables(flags, advances)
    | SplitBroken() => let
            val () = bufn_free(flags)
            val () = bufn_free(advances)
        in
            metrics_fallback(length)
        end

fn split_tables{L:nat | L <= 536870910}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    flags: BufN(L + 1),
    advances: BufN(4 * L + 4),
    length: int(L),
    options: FontSpanOptions
):<1> WrapTablesOf(L) = let
    val walk = (
        if split_walk(f, assets, cache, source, flags, advances, length, options) then
            SplitWhole()
        else
            SplitBroken()
    ): SplitWalk
in
    split_result(walk, flags, advances, length)
end

fn split_metrics{L:nat | L <= 536870910}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    source: !Buf,
    length: int(L),
    options: FontSpanOptions
):<1> WrapTablesOf(L) =
    split_tables(
        f,
        assets,
        cache,
        source,
        analyzed(assets, source, length),
        bufn_make(arith_add(arith_mul(4, length), 4)),
        length,
        options
    )

fn metrics_result{L:nat | L <= 536870910}(
    error: Option_vt(FontSpanFailure),
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    b: !Buf,
    length: int(L),
    options: FontSpanOptions
):<1> WrapTablesOf(L) =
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

fn session_metrics{L:nat | L <= 536870910}(
    f: !Font,
    session: &FontTextSession >> FontTextSession,
    b: !Buf,
    length: int(L)
):<1> WrapTablesOf(L) = let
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

fn active_metrics{L:nat | L <= 536870910}(
    f: !Font,
    state: &Option_vt(FontTextSession) >> _,
    b: !Buf,
    length: int(L)
):<1> WrapTablesOf(L) =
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
implement font_text_wrap_metrics(f, b, length) =
    if length < 0 then
        WrapMetricsRefused()
    else if length <= 536870910 then let
        var state = font_text_take(f)
        val result = active_metrics(f, state, b, length)
        val () = font_text_put(f, state)
    in
        WrapMetricsReady(length, result)
    end else
        WrapMetricsRefused()
