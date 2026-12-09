#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/text/font_text_metrics.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/span/font_span_types.sats"

fun trace(on: bool, k: FontTextMetricKey): void =
    if on then
        println!("event=metric_miss length=", k.length, " bucket=", k.bucket)
    else
        ()

#define MAIN_BUCKETS 8192
#define MAIN_ARENA 2097152
#define SMALL_BUCKETS 1024
#define SMALL_ARENA 262144
implement font_text_metrics_make(on) =
    FontTextMetrics(
        bufn_make(208 * MAIN_BUCKETS),
        bufn_make(MAIN_ARENA),
        MAIN_BUCKETS,
        MAIN_ARENA,
        0,
        on
    )

implement font_text_metrics_make_small(on) =
    FontTextMetrics(
        bufn_make(208 * SMALL_BUCKETS),
        bufn_make(SMALL_ARENA),
        SMALL_BUCKETS,
        SMALL_ARENA,
        0,
        on
    )

implement font_text_metrics_dispose(m) = let
    val+ ~FontTextMetrics(table, arena, nb, na, cursor, on) = m
    val () = bufn_free(arena)
in
    bufn_free(table)
end

fun word{b:pos | 208 * b <= SZ_MAX}{s,f:nat | s < 4 * b; f < 13}(
    t: !BufN(208 * b),
    nb: int(b),
    slot: int(s),
    field: int(f)
): I32 = bufn_get32(t, 13 * slot + field)

(* The recorded pixel width of a slot: it is written as the word at field 8 and is below 2^24, so on the little-endian
   host (src/airlock.cats asserts it) its three low bytes hold it whole and the high byte is 0. Read byte by byte, the
   value is below 2^24 by the type of a byte: no run-time test. *)
fun stored_width{b:pos | 208 * b <= SZ_MAX}{s:nat | s < 4 * b}(
    t: !BufN(208 * b),
    nb: int(b),
    slot: int(s)
): [v:nat | v <= SPAN_PX_MAX] int(v) = let
    val at = 4 * (13 * slot + 8)
    val low = bufn_get(t, at)
    val middle = bufn_get(t, at + 1)
    val high = bufn_get(t, at + 2)
in
    low + 256 * middle + 65536 * high
end

(* The matching way, in a flat record: found => at < 4*b, otherwise at = 0. *)
typedef MetricWay(b:int) = [f:bool][k:int | (f && k >= 0 && k < 4 * b) || (~f && k == 0)] @{
    found = bool(f),
    at = int(k)
}

fun find{b,a:pos | 208 * b <= SZ_MAX; a <= SZ_MAX}{n,i:nat | i + n <= 4 * b} .<n>. (
    left: int(n),
    table: !BufN(208 * b),
    nb: int(b),
    arena: !BufN(a),
    na: int(a),
    b: !Buf,
    k: FontTextMetricKey,
    i: int(i)
): MetricWay(b) =
    if left = 0 then
        @{found = false, at = 0}
    else if font_text_metric_matches(table, nb, arena, na, b, k, i) then
        @{found = true, at = i}
    else
        find(left - 1, table, nb, arena, na, b, k, i + 1)

(* The key's bucket (0..8191) reduced to this table's b buckets. *)
(* The main table has 8192 buckets, so its bucket is the hash itself: no division on that path. *)
fun bucket_in{h:nat}{b:pos}(h: int(h), nb: int(b)): [r:nat | r < b] int(r) =
    if h < nb then h else h % nb

fun base_of{b:pos | 208 * b <= SZ_MAX}(
    k: FontTextMetricKey,
    nb: int(b)
): [x:nat | x + 4 <= 4 * b] int(x) = 4 * bucket_in(k.bucket, nb)

(* A miss: the flag is false and the value is 0, as the record type states. *)
fun absent(): FontTextMetricRead = @{found = false, value = 0}

(* The length is parsed once against the source: 0 <= n <= buf_len(b), so it is a size and the key is built from
   a natural. A length outside that range is a miss (and is not traced: no key exists for it). *)
implement font_text_metrics_lookup(m, f, b, n0, px) = let
    val n = airlock_int(n0)
in
    if n >= 0 then (
        if n <= buf_len(b) then let
            val+ FontTextMetrics(table, arena, nb, na, cursor, on) = m
            val k = font_text_metric_key(f, b, n, px)
        in
            case+ find(4, table, nb, arena, na, b, k, base_of(k, nb)) of
            | @{found = true, at = i} => let
                    val v = stored_width(table, nb, i)
                in
                    @{found = true, value = v}
                end
            | @{found = false, at = _} => let
                    val () = trace(on, k)
                in
                    absent()
                end
        end else
            absent()
    ) else
        absent()
end

fun record{b:pos | 208 * b <= SZ_MAX}(
    t: !BufN(208 * b),
    nb: int(b),
    slot: natLt(4 * b),
    k: FontTextMetricKey,
    offset: int,
    value: [v:nat | v <= SPAN_PX_MAX] int(v)
): void = let
    val () = bufn_set32(t, 13 * slot + 1, offset)
    val () = bufn_set32(t, 13 * slot + 2, k.length)
    val () = bufn_set32(t, 13 * slot + 3, k.px)
    val () = bufn_set32(t, 13 * slot + 4, k.primaryGeneration)
    val () = bufn_set32(t, 13 * slot + 5, k.fallbackGeneration)
    val () = bufn_set32(t, 13 * slot + 6, k.primary)
    val () = bufn_set32(t, 13 * slot + 7, k.fallback)
    val () = bufn_set32(t, 13 * slot + 8, value)
    val () = bufn_set32(t, 13 * slot + 9, k.symbol)
    val () = bufn_set32(t, 13 * slot + 10, k.symbolGeneration)
    val () = bufn_set32(t, 13 * slot + 11, k.emoji)
    val () = bufn_set32(t, 13 * slot + 12, k.emojiGeneration)
in
    bufn_set32(t, 13 * slot, 1)
end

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
): Copy =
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

fun vacant{b:pos | 208 * b <= SZ_MAX}{n,i:nat | i + n <= 4 * b} .<n>. (
    left: int(n),
    table: !BufN(208 * b),
    nb: int(b),
    i: int(i),
    victim: natLt(4 * b)
): natLt(4 * b) =
    if left = 0 then
        victim
    else if word(table, nb, i, 0) = 0 then
        i
    else
        vacant(left - 1, table, nb, i + 1, victim)

(* The rotating victim is the first way plus cursor mod 4: the cursor is a natural (it lies inside the arena). *)
fun victim_of{b:pos | 208 * b <= SZ_MAX}{x:nat | x + 4 <= 4 * b}(
    nb: int(b),
    base: int(x),
    cursor: Nat
): natLt(4 * b) = base + cursor % 4

fun admission{b,a:pos | 208 * b <= SZ_MAX; a <= SZ_MAX}(
    t: !BufN(208 * b),
    arena: !BufN(a),
    na: int(a),
    nb: int(b),
    b: !Buf,
    k: FontTextMetricKey,
    cursor: Nat
): natLt(4 * b) = let
    val base = base_of(k, nb)
in
    case+ find(4, t, nb, arena, na, b, k, base) of
    | @{found = true, at = i} => i
    | @{found = false, at = _} => vacant(4, t, nb, base, victim_of(nb, base, cursor))
end

fun zeroed{b:pos | 208 * b <= SZ_MAX}(t: &BufN(208 * b) >> BufN(208 * b), nb: int(b)): void = let
    var raw: Buf = buf_index_close(t)
    val () = buf_zero(raw)
    val [c:int] reopened = buf_index_open(raw)
in
    if bufn_capacity(reopened) = 208 * nb then
        t := reopened
    else let
        val () = bufn_free(reopened)
    in
        t := bufn_make(208 * nb)
    end
end

(* The write starts at the cursor while the key still fits what is left of the arena (n <= a - cursor), else at 0. *)
fun start_of{a:pos | a <= SZ_MAX}{n:nat | n <= a}(
    cursor: natLte(a),
    n: int(n),
    na: int(a)
): [s:nat | s + n <= a] int(s) = if n <= na - cursor then cursor else 0

(* The cursor after a write: behind the key just copied, or at its start when nothing was recorded. *)
fun cursor_after{a:pos | a <= SZ_MAX}{n,s:nat | s + n <= a}(
    done: Copy,
    start: int(s),
    n: int(n),
    na: int(a)
): natLte(a) =
    case+ done of
    | Copied() => start + n
    | Stopped() => start

(* In place: the owner keeps its box; the table is zeroed when the arena wraps. *)
fun insert_at(
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: !Buf,
    n0: int,
    px: int,
    value: [v:nat | v <= SPAN_PX_MAX] int(v)
): void = let
    val+ @FontTextMetrics(table, arena, nb, na, cursor, on) = m
    val n = airlock_int(n0)
in
    if n >= 0 then (
        if n <= na then let
            val () = if cursor > na - n then zeroed(table, nb) else ()
            val start = start_of(cursor, n, na)
            val k = font_text_metric_key(f, b, n, px)
            val copied = copy(n, arena, b, start, 0)
            val () =
                case+ copied of
                | Copied() => let
                        val target = admission(table, arena, na, nb, b, k, start)
                    in
                        record(table, nb, target, k, start, value)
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
    ) else let
        prval () = fold@(m)
    in
        ()
    end
end

implement font_text_metrics_insert_width(m, f, b, n, px, value) =
    if ige(n, 0) andalso ile(n, buf_len(b)) then
        insert_at(m, f, b, n, px, value)
    else
        ()

implement font_text_metrics_insert(m, f, b, n, px, value) = let
    val v = airlock_int(value)
in
    if v < 0 then
        ()
    else if v > 16777215 then
        ()
    else
        font_text_metrics_insert_width(m, f, b, n, px, v)
end
