#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/text/font_text_metrics.sats"
staload "data_font/resources/font.sats"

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

fun word{b:pos}{s,f:nat | s < 4 * b; f < 13}(
    t: !BufN(208 * b),
    nb: int(b),
    slot: int(s),
    field: int(f)
): int = bufn_get32(t, 13 * slot + field)

(* The matching way, in a flat record: found => at < 4*b, otherwise at = 0. *)
typedef MetricWay(b:int) = [f:bool][k:int | (f && k >= 0 && k < 4 * b) || (~f && k == 0)] @{
    found = bool(f),
    at = int(k)
}

fun find{b,a:pos}{n,i:nat | i + n <= 4 * b} .<n>. (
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
    if h < nb then
        h
    else let
        val (_ | r) = g1int_nmod2(h, nb)
    in
        r
    end

fun base_of{b:pos}(k: FontTextMetricKey, nb: int(b)): [x:nat | x + 4 <= 4 * b] int(x) =
    4 * bucket_in(k.bucket, nb)

implement font_text_metrics_lookup(m, f, b, n, px) =
    if ilt(n, 0) orelse igt(n, buf_len(b)) then
        @{found = false, value = 0}
    else let
        val+ FontTextMetrics(table, arena, nb, na, cursor, on) = m
        val k = font_text_metric_key(f, b, n, px)
    in
        case+ find(4, table, nb, arena, na, b, k, base_of(k, nb)) of
        | @{found = true, at = i} => @{found = true, value = word(table, nb, i, 8)}
        | @{found = false, at = _} => let
                val () = trace(on, k)
            in
                @{found = false, value = 0}
            end
    end

fun record{b:pos}(
    t: !BufN(208 * b),
    nb: int(b),
    slot: natLt(4 * b),
    k: FontTextMetricKey,
    offset: int,
    value: int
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

(* false when a byte lies past the logical length of b (buf_peek reports ~1): nothing is then recorded. *)
fun copy{a:pos}{n,o,i:nat | o + i + n <= a} .<n>. (
    left: int(n),
    arena: !BufN(a),
    b: !Buf,
    offset: int(o),
    i: int(i)
): bool =
    if left = 0 then
        true
    else let
        val v = buf_peek(b, i)
    in
        if v < 0 then
            false
        else let
            val () = bufn_set(arena, offset + i, v)
        in
            copy(left - 1, arena, b, offset, i + 1)
        end
    end

fun vacant{b:pos}{n,i:nat | i + n <= 4 * b} .<n>. (
    left: int(n),
    table: !BufN(208 * b),
    nb: int(b),
    i: int(i),
    victim: natLt(4 * b)
): natLt(4 * b) =
    if left = 0 then
        victim
    else if ieq(word(table, nb, i, 0), 0) then
        i
    else
        vacant(left - 1, table, nb, i + 1, victim)

(* The rotating victim is the first way plus cursor mod 4, parsed once into 0..3. *)
fun victim_of{b:pos}{x:nat | x + 4 <= 4 * b}(
    nb: int(b),
    base: int(x),
    cursor: int
): natLt(4 * b) = let
    val r = airlock_int(imod(cursor, 4))
in
    if r >= 0 then
        (if r < 4 then base + r else base)
    else
        base
end

fun admission{b,a:pos}(
    t: !BufN(208 * b),
    arena: !BufN(a),
    na: int(a),
    nb: int(b),
    b: !Buf,
    k: FontTextMetricKey,
    cursor: int
): natLt(4 * b) = let
    val base = base_of(k, nb)
in
    case+ find(4, t, nb, arena, na, b, k, base) of
    | @{found = true, at = i} => i
    | @{found = false, at = _} => vacant(4, t, nb, base, victim_of(nb, base, cursor))
end

fun zeroed{b:pos}(t: &BufN(208 * b) >> BufN(208 * b), nb: int(b)): void = let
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

(* The write start is parsed once: start + n stays inside the arena, else the table restarts at 0. *)
fun start_of{a:pos}{n:nat | n <= a}(
    cursor: int,
    n: int(n),
    na: int(a)
): [s:nat | s + n <= a] int(s) = let
    val c = airlock_int(cursor)
in
    if c >= 0 then
        (if c + n <= na then c else 0)
    else
        0
end

(* In place: the owner keeps its box; the table is zeroed when the arena wraps. *)
fun insert_at(
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: !Buf,
    n0: int,
    px: int,
    value: int
): void = let
    val+ @FontTextMetrics(table, arena, nb, na, cursor, on) = m
    val n = airlock_int(n0)
in
    if n >= 0 then (
        if n <= na then let
            val fits = igt(cursor, isub(na, n))
            val () = if fits then zeroed(table, nb) else ()
            val start = start_of(cursor, n, na)
            val k = font_text_metric_key(f, b, n, px)
            val copied = copy(n, arena, b, start, 0)
            val () =
                if copied then let
                    val target = admission(table, arena, na, nb, b, k, start)
                    val () = record(table, nb, target, k, start, value)
                in
                    cursor := iadd(start, n)
                end else
                    cursor := start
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

implement font_text_metrics_insert(m, f, b, n, px, value) =
    if ige(n, 0) andalso ile(n, buf_len(b)) andalso ige(value, 0) then
        insert_at(m, f, b, n, px, value)
    else
        ()
