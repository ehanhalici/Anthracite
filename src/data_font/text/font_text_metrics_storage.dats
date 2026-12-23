#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "mem_array.hats"
staload "flag.sats"
staload "data_font/text/font_text_metrics.sats"
staload "data_font/resources/font.sats"
staload "foundation/work_tally.sats"
staload "data_font/text/span/font_span_types.sats"

fn trace(f: !Font, on: Toggle, k: FontTextMetricKey):<!wrt> void =
    case+ on of
    | On() => font_report(f, ReportFont(ReportMetricMiss(k.length, k.bucket)))
    | Off() => ()

#define MAIN_BUCKETS 8192
#define MAIN_ARENA 2097152
#define SMALL_BUCKETS 1024
#define SMALL_ARENA 262144

fn vacant_row{a:pos}():<> MetricRow(a) =
    @{
        taken = false,
        offset = 0,
        length = 0,
        px = 0,
        primaryGeneration = 0,
        fallbackGeneration = 0,
        primary = ~1,
        fallback = ~1,
        value = 0,
        symbol = ~1,
        symbolGeneration = 0,
        emoji = ~1,
        emojiGeneration = 0
    }

fn made{b,a:pos | 4 * b <= SZ_MAX; a <= SZ_MAX}(
    nb: int(b),
    na: int(a),
    on: Toggle
):<1> FontTextMetrics =
    FontTextMetrics(
        mem_array_make_elt<MetricRow(a)>(i2sz(4 * nb), vacant_row{a}()),
        bufn_make(na),
        nb,
        na,
        0,
        on
    )

implement font_text_metrics_make(on) = made{MAIN_BUCKETS,MAIN_ARENA}(MAIN_BUCKETS, MAIN_ARENA, on)

implement font_text_metrics_make_small(on) =
    made{SMALL_BUCKETS,SMALL_ARENA}(SMALL_BUCKETS, SMALL_ARENA, on)

implement font_text_metrics_dispose(m) = let
    val+ ~FontTextMetrics{b,a}{l}(table, arena, nb, na, cursor, on) = m
    val () = bufn_free(arena)
in
    mem_array_free<MetricRow(a)>(table, i2sz(4 * nb))
end

(* The matching way, in a flat record: found => at < 4*b, otherwise at = 0. *)
typedef MetricWay(b:int) = [f:bool][k:int | (f && k >= 0 && k < 4 * b) || (~f && k == 0)] @{
    found = bool(f),
    at = int(k)
}

fun find{b,a:pos | 4 * b <= SZ_MAX; a <= SZ_MAX}{l:addr}{n,i:nat | i + n <= 4 * b} .<n>. (
    left: int(n),
    table: !arrayptr(MetricRow(a), l, 4 * b),
    arena: !BufN(a),
    b: !Buf,
    k: FontTextMetricKey,
    i: int(i)
):<1> MetricWay(b) =
    if left = 0 then
        @{found = false, at = 0}
    else if font_text_metric_matches{b,a}{l}(table, arena, b, k, i) then
        @{found = true, at = i}
    else
        find{b,a}{l}(left - 1, table, arena, b, k, i + 1)

(* The key's bucket (0..8191) reduced to this table's b buckets. *)
(* The main table has 8192 buckets, so its bucket is the hash itself: no division on that path. *)
fn bucket_in{h:nat}{b:pos}(h: int(h), nb: int(b)):<> [r:nat | r < b] int(r) =
    if h < nb then h else h % nb

fn base_of{b:pos | 4 * b <= SZ_MAX}(
    k: FontTextMetricKey,
    nb: int(b)
):<> [x:nat | x + 4 <= 4 * b] int(x) = 4 * bucket_in(k.bucket, nb)

(* A miss: the flag is false and the value is 0, as the record type states. *)
fn absent():<> FontTextMetricRead = @{found = false, value = 0}

(* The length is compared once against the source: n <= buf_len(b), so it is a size. A length past it
   is a miss (and is not traced: no key exists for it). *)
implement font_text_metrics_lookup(m, f, b, n, px) =
    if n <= buf_len(b) then let
        val+ FontTextMetrics{b,a}{l}(table, arena, nb, na, cursor, on) = m
        val k = font_text_metric_key(f, b, n, px)
    in
        case+ find{b,a}{l}(4, table, arena, b, k, base_of(k, nb)) of
        | @{found = true, at = i} => let
                val row = arrayptr_get_at<MetricRow(a)>(table, i2sz(i))
                val v = row.value
            in
                @{found = true, value = v}
            end
        | @{found = false, at = _} => let
                val () = trace(f, on, k)
            in
                absent()
            end
    end else
        absent()

(* The row of a key whose bytes are the arena's at offset. *)
fn row_of{a:nat}{o,n:nat | o + n <= a}(
    k: FontTextMetricKey,
    offset: int(o),
    length: int(n),
    value: [v:nat | v <= SPAN_PX_MAX] int(v)
):<> MetricRow(a) =
    @{
        taken = true,
        offset = offset,
        length = length,
        px = k.px,
        primaryGeneration = k.primaryGeneration,
        fallbackGeneration = k.fallbackGeneration,
        primary = k.primary,
        fallback = k.fallback,
        value = value,
        symbol = k.symbol,
        symbolGeneration = k.symbolGeneration,
        emoji = k.emoji,
        emojiGeneration = k.emojiGeneration
    }

(* Whether the key bytes were all copied: Stopped when a byte lies past the logical length of b (buf_peek reports ~1),
   and nothing is then recorded. *)
datatype Copy =
      Copied
    | Stopped

fun copy{a:pos | a <= SZ_MAX}{n,o,i:nat | o + i + n <= a} .<n>. (
    left: int(n),
    arena: !BufN(a),
    b: !Buf,
    offset: int(o),
    i: int(i)
):<1> Copy =
    if left = 0 then
        Copied()
    else let
        val v = buf_peek(b, i)
    in
        if v < 0 then
            Stopped()
        else let
            val () = bufn_set(arena, offset + i, v)
        in
            copy(left - 1, arena, b, offset, i + 1)
        end
    end

fun vacant{b,a:pos | 4 * b <= SZ_MAX}{l:addr}{n,i:nat | i + n <= 4 * b} .<n>. (
    left: int(n),
    table: !arrayptr(MetricRow(a), l, 4 * b),
    i: int(i),
    victim: natLt(4 * b)
):<> natLt(4 * b) =
    if left = 0 then
        victim
    else if (arrayptr_get_at<MetricRow(a)>(table, i2sz(i))).taken then
        vacant{b,a}{l}(left - 1, table, i + 1, victim)
    else
        i

(* The rotating victim is the first way plus cursor mod 4: the cursor is a natural (it lies inside the arena). *)
fn victim_of{b:pos | 4 * b <= SZ_MAX}{x:nat | x + 4 <= 4 * b}(
    nb: int(b),
    base: int(x),
    cursor: Nat
):<> natLt(4 * b) = base + cursor % 4

fn admission{b,a:pos | 4 * b <= SZ_MAX; a <= SZ_MAX}{l:addr}(
    t: !arrayptr(MetricRow(a), l, 4 * b),
    arena: !BufN(a),
    nb: int(b),
    b: !Buf,
    k: FontTextMetricKey,
    cursor: Nat
):<1> natLt(4 * b) = let
    val base = base_of(k, nb)
in
    case+ find{b,a}{l}(4, t, arena, b, k, base) of
    | @{found = true, at = i} => i
    | @{found = false, at = _} => vacant{b,a}{l}(4, t, base, victim_of(nb, base, cursor))
end

(* The write starts at the cursor while the key still fits what is left of the arena (n <= a - cursor), else at 0. *)
fn start_of{a:pos | a <= SZ_MAX}{n:nat | n <= a}(
    cursor: natLte(a),
    n: int(n),
    na: int(a)
):<> [s:nat | s + n <= a] int(s) = if n <= na - cursor then cursor else 0

(* The cursor after a write: behind the key just copied, or at its start when nothing was recorded. *)
fn cursor_after{a:pos | a <= SZ_MAX}{n,s:nat | s + n <= a}(
    done: Copy,
    start: int(s),
    n: int(n),
    na: int(a)
):<> natLte(a) =
    case+ done of
    | Copied() => start + n
    | Stopped() => start

(* Every row of the table made vacant: the arena starts over, so no recorded key keeps its bytes. *)
fun vacated{b,a:pos | 4 * b <= SZ_MAX}{l:addr}{n:nat | n <= 4 * b} .<n>. (
    left: int(n),
    table: !arrayptr(MetricRow(a), l, 4 * b)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = arrayptr_set_at<MetricRow(a)>(table, i2sz(left - 1), vacant_row{a}())
    in
        vacated{b,a}{l}(left - 1, table)
    end

(* In place: the owner keeps its box; the table is emptied when the arena wraps. *)
fn insert_at{n:nat}(
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: !Buf,
    n: int(n),
    px: FontPx,
    value: [v:nat | v <= SPAN_PX_MAX] int(v)
):<1> void = let
    val+ @FontTextMetrics{b,a}{l}(table, arena, nb, na, cursor, on) = m
in
    if n <= na then let
        val () =
            if cursor > na - n then
                vacated{b,a}{l}(4 * nb, table)
            else
                ()
        val start = start_of(cursor, n, na)
        val k = font_text_metric_key(f, b, n, px)
        val copied = copy(n, arena, b, start, 0)
        val () =
            case+ copied of
            | Copied() => let
                    val target = admission{b,a}{l}(table, arena, nb, b, k, start)
                in
                    arrayptr_set_at<MetricRow(a)>(
                        table,
                        i2sz(target),
                        row_of{a}(k, start, n, value)
                    )
                end
            | Stopped() => ()
        val () = cursor := cursor_after(copied, start, n, na)
        prval () = fold@(m)
    in
        ()
    end else let
        prval () = fold@(m)
    in
        ()
    end
end

implement font_text_metrics_insert_width(m, f, b, n, px, value) =
    if n <= buf_len(b) then
        insert_at(m, f, b, n, px, value)
    else
        ()
