#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/unicode/unicode_sort.sats"

(* The table is t words of rows of w words; every loop below is proven against
   the owner capacities (4*t <= n and 4*t <= s) with a word-count measure, so no
   index needs a run-time check. The counters hold word offsets (rank * width).
   A key outside 0..255 for a round (a negative scalar) and a scatter target
   outside the table are explicit rejections: the round answers false. *)
fun key_of(word: int, divisor: int): int = imod(idiv(word, divisor), 256)

(* 256 counters of one word: 1024 bytes, so every key below 256 is a proven slot. *)
viewtypedef Counters = BufN(1024)

fun zero_counters{i:nat | i <= 256} .<256-i>. (counters: !Counters, i: int(i)): void =
    if i < 256 then let
        val () = bufn_set32(counters, i, 0)
    in
        zero_counters(counters, i + 1)
    end else
        ()

fun count_keys{n,t,w,c,o,r:nat | 4 * t <= n; c < w; o + r <= t} .<r>. (
    r: int(r),
    rows: !BufN(n),
    counters: !Counters,
    o: int(o),
    w: int(w),
    column: int(c),
    divisor: int
): bool =
    if r < w then
        true
    else let
        val key = airlock_int(key_of(bufn_get32(rows, o + column), divisor))
    in
        if key >= 0 then (
            if key < 256 then let
                val () = bufn_set32(counters, key, iadd(bufn_get32(counters, key), w))
            in
                count_keys{n,t,w,c,o + w,r - w}(r - w, rows, counters, o + w, w, column, divisor)
            end else
                false
        ) else
            false
    end

fun prefixes{n:nat}{i:nat | i + n <= 256} .<n>. (
    n: int(n),
    counters: !Counters,
    i: int(i),
    total: int
): void =
    if n = 0 then
        ()
    else let
        val size = bufn_get32(counters, i)
        val () = bufn_set32(counters, i, total)
    in
        prefixes(n - 1, counters, i + 1, iadd(total, size))
    end

fun copy_words{n,s,t,o,q,k,j:nat | 4 * t <= n; 4 * t <= s; o + k <= t; q + k <= t; j <= k} .<k-j>. (
    source: !BufN(n),
    output: !BufN(s),
    o: int(o),
    q: int(q),
    k: int(k),
    j: int(j)
): void =
    if j < k then let
        val () = bufn_set32(output, q + j, bufn_get32(source, o + j))
    in
        copy_words{n,s,t,o,q,k,j + 1}(source, output, o, q, k, j + 1)
    end else
        ()

fun place{n,s,t,w,o:nat}{q:int | 4 * t <= n; 4 * t <= s; o + w <= t}(
    source: !BufN(n),
    output: !BufN(s),
    counters: !Counters,
    t: int(t),
    o: int(o),
    w: int(w),
    key: [k:nat | k < 256] int(k),
    target: int(q)
): bool =
    if target >= 0 then (
        if target + w <= t then let
            val () = copy_words{n,s,t,o,q,w,0}(source, output, o, target, w, 0)
            val () = bufn_set32(counters, key, target + w)
        in
            true
        end else
            false
    ) else
        false

fun scatter{n,s,t,w,c,o,r:nat | 4 * t <= n; 4 * t <= s; c < w; o + r <= t} .<r>. (
    t: int(t),
    r: int(r),
    source: !BufN(n),
    output: !BufN(s),
    counters: !Counters,
    o: int(o),
    w: int(w),
    column: int(c),
    divisor: int
): bool =
    if r < w then
        true
    else let
        val key = airlock_int(key_of(bufn_get32(source, o + column), divisor))
    in
        if key >= 0 then (
            if key < 256 then (
                if place(
                    source,
                    output,
                    counters,
                    t,
                    o,
                    w,
                    key,
                    airlock_int(bufn_get32(counters, key))
                )
                then
                    scatter(t, r - w, source, output, counters, o + w, w, column, divisor)
                else
                    false
            ) else
                false
        ) else
            false
    end

fun round{n,s,t,w,c:nat | 4 * t <= n; 4 * t <= s; c < w}(
    source: !BufN(n),
    output: !BufN(s),
    counters: !Counters,
    t: int(t),
    w: int(w),
    column: int(c),
    divisor: int
): bool = let
    val () = zero_counters(counters, 0)
in
    if count_keys{n,t,w,c,0,t}(t, source, counters, 0, w, column, divisor) then let
        val () = prefixes(256, counters, 0, 0)
    in
        scatter(t, t, source, output, counters, 0, w, column, divisor)
    end else
        false
end

(* Three rounds end in the scratch table: the result is copied back. *)
fun back{n,s,t:nat | 4 * t <= n; 4 * t <= s}(
    scratch: !BufN(s),
    rows: !BufN(n),
    t: int(t)
): bool = let
    val () = copy_words{s,n,t,0,0,t,0}(scratch, rows, 0, 0, t, 0)
in
    true
end

fun rounds3{n,s,t,w,c:nat | 4 * t <= n; 4 * t <= s; c < w}(
    rows: !BufN(n),
    scratch: !BufN(s),
    counters: !Counters,
    t: int(t),
    w: int(w),
    column: int(c)
): bool =
    round(rows, scratch, counters, t, w, column, 1)
        andalso round(scratch, rows, counters, t, w, column, 256)
        andalso round(rows, scratch, counters, t, w, column, WORD16_MODULUS)
        andalso back(scratch, rows, t)

(* Four rounds end in the rows table. *)
fun rounds4{n,s,t,w,c:nat | 4 * t <= n; 4 * t <= s; c < w}(
    rows: !BufN(n),
    scratch: !BufN(s),
    counters: !Counters,
    t: int(t),
    w: int(w),
    column: int(c)
): bool =
    round(rows, scratch, counters, t, w, column, 1)
        andalso round(scratch, rows, counters, t, w, column, 256)
        andalso round(rows, scratch, counters, t, w, column, WORD16_MODULUS)
        andalso round(scratch, rows, counters, t, w, column, 16777216)

fun with_scratch{n,t,w,c:nat | 4 * t <= n; c < w}(
    rows: !BufN(n),
    t: int(t),
    w: int(w),
    column: int(c),
    wide: bool
): bool = let
    val scratch = bufn_make(4 * t + 4)
    val counters = bufn_make(1024)
    val ok =
        if wide then
            rounds4(rows, scratch, counters, t, w, column)
        else
            rounds3(rows, scratch, counters, t, w, column)
    val () = bufn_free(scratch)
    val () = bufn_free(counters)
in
    ok
end

fun checked{n:nat}(rows: !BufN(n), count: int, width: int, key_column: int, wide: bool): bool = let
    val w = airlock_int(width)
    val c = airlock_int(key_column)
    val t = airlock_int(imul(count, width))
in
    if w >= 1 then (
        if c >= 0 then (
            if c < w then (
                if t >= 0 then (
                    if 4 * t <= bufn_capacity(rows) then
                        with_scratch(rows, t, w, c, wide)
                    else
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

implement unicode_rows_sort(rows, count, width, key_column) =
    checked(rows, count, width, key_column, false)

implement word_rows_sort(rows, count, width, key_column) =
    checked(rows, count, width, key_column, true)
