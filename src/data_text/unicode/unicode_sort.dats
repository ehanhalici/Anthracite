#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/saturating.hats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/unicode/unicode_sort.sats"

(* The table is t words of rows of w words; every loop below is proven against
   the owner capacities (4*t <= n and 4*t <= s) with a word-count measure, so no
   index needs a run-time check. The counters hold word offsets (rank * width).
   A key outside 0..255 for a round (a negative scalar) and a scatter target
   outside the table are explicit rejections: the round answers false. The counters are scratch
   words: their sum (the table's t words) is not in their type, so a counter is read back as a
   stored word and a scatter target is checked against the table (place). *)

(* The divisor of a round: the key is the byte (word / divisor) % 256 (C truncation). *)
typedef Divisor = [d:int | d == 1 || d == 256 || d == 65536 || d == 16777216] int(d)

(* The round's key of a row's key word: a byte of it, ~1 for a negative word (the caller rejects
   it). *)
fn key_of{c,i:nat | c <= SZ_MAX; 4 * i + 4 <= c}(
    rows: !BufN(c),
    i: int(i),
    divisor: Divisor
):<> [k:int | ~1 <= k; k < 256] int(k) = let
    val word = bufn_get32(rows, i)
in
    if word < 0 then
        ~1
    else if divisor = 1 then
        word % 256
    else if divisor = 256 then
        word / 256 % 256
    else if divisor = 65536 then
        word / 65536 % 256
    else
        word / 16777216 % 256
end

(* 256 counters of one word: 1024 bytes, so every key below 256 is a proven slot. *)
viewtypedef Counters = BufN(1024)

fun zero_counters{i:nat | i <= 256} .<256-i>. (counters: !Counters, i: int(i)):<!wrt> void =
    if i < 256 then let
        val () = bufn_set32(counters, i, 0)
    in
        zero_counters(counters, i + 1)
    end else
        ()

fun count_keys{n,t,w,c,o,r:nat | n <= SZ_MAX; 4 * t <= n; c < w; o + r <= t} .<r>. (
    r: int(r),
    rows: !BufN(n),
    counters: !Counters,
    o: int(o),
    w: int(w),
    column: int(c),
    divisor: Divisor
):<!wrt> bool =
    if r < w then
        true
    else let
        val key = key_of(rows, o + column, divisor)
    in
        if key < 0 then
            false
        else if key < 256 then let
            val () = bufn_set32(counters, key, saturating_sum(bufn_get32(counters, key), w))
        in
            count_keys{n,t,w,c,o + w,r - w}(r - w, rows, counters, o + w, w, column, divisor)
        end else
            false
    end

fun prefixes{n:nat}{i:nat | i + n <= 256}{t:int | I32_MIN <= t; t <= I32_MAX} .<n>. (
    n: int(n),
    counters: !Counters,
    i: int(i),
    total: int(t)
):<!wrt> void =
    if n = 0 then
        ()
    else let
        val size = bufn_get32(counters, i)
        val () = bufn_set32(counters, i, total)
    in
        prefixes(n - 1, counters, i + 1, saturating_sum(total, size))
    end

fun copy_words
    {n,s,t,o,q,k,j:nat | n <= SZ_MAX; 4 * t <= n; 4 * t <= s; o + k <= t; q + k <= t; j <= k}
    .<k-j>.
(source: !BufN(n), output: !BufN(s), o: int(o), q: int(q), k: int(k), j: int(j)):<!wrt> void =
    if j < k then let
        val () = bufn_set32(output, q + j, bufn_get32(source, o + j))
    in
        copy_words{n,s,t,o,q,k,j + 1}(source, output, o, q, k, j + 1)
    end else
        ()

fn place{n,s,t,w,o:nat}{q:int | n <= SZ_MAX; 4 * t <= n; 4 * t <= s; o + w <= t}(
    source: !BufN(n),
    output: !BufN(s),
    counters: !Counters,
    t: int(t),
    o: int(o),
    w: int(w),
    key: [k:nat | k < 256] int(k),
    target: int(q)
):<!wrt> bool =
    if target < 0 then
        false
    else if target <= t - w then let
        val () = copy_words{n,s,t,o,q,w,0}(source, output, o, target, w, 0)
        val () = bufn_set32(counters, key, target + w)
    in
        true
    end else
        false

fun scatter{n,s,t,w,c,o,r:nat | n <= SZ_MAX; 4 * t <= n; 4 * t <= s; c < w; o + r <= t} .<r>. (
    t: int(t),
    r: int(r),
    source: !BufN(n),
    output: !BufN(s),
    counters: !Counters,
    o: int(o),
    w: int(w),
    column: int(c),
    divisor: Divisor
):<!wrt> bool =
    if r < w then
        true
    else let
        val key = key_of(source, o + column, divisor)
    in
        if key < 0 then
            false
        else if key >= 256 then
            false
        else if place(source, output, counters, t, o, w, key, bufn_get32(counters, key)) then
            scatter(t, r - w, source, output, counters, o + w, w, column, divisor)
        else
            false
    end

fn round{n,s,t,w,c:nat | n <= SZ_MAX; s <= SZ_MAX; 4 * t <= n; 4 * t <= s; c < w}(
    source: !BufN(n),
    output: !BufN(s),
    counters: !Counters,
    t: int(t),
    w: int(w),
    column: int(c),
    divisor: Divisor
):<!wrt> bool = let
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
fn back{n,s,t:nat | s <= SZ_MAX; 4 * t <= n; 4 * t <= s}(
    scratch: !BufN(s),
    rows: !BufN(n),
    t: int(t)
):<!wrt> bool = let
    val () = copy_words{s,n,t,0,0,t,0}(scratch, rows, 0, 0, t, 0)
in
    true
end

fn rounds3{n,s,t,w,c:nat | n <= SZ_MAX; s <= SZ_MAX; 4 * t <= n; 4 * t <= s; c < w}(
    rows: !BufN(n),
    scratch: !BufN(s),
    counters: !Counters,
    t: int(t),
    w: int(w),
    column: int(c)
):<!wrt> bool =
    round(rows, scratch, counters, t, w, column, 1)
        andalso round(scratch, rows, counters, t, w, column, 256)
        andalso round(rows, scratch, counters, t, w, column, WORD16_MODULUS)
        andalso back(scratch, rows, t)

(* Four rounds end in the rows table. *)
fn rounds4{n,s,t,w,c:nat | n <= SZ_MAX; s <= SZ_MAX; 4 * t <= n; 4 * t <= s; c < w}(
    rows: !BufN(n),
    scratch: !BufN(s),
    counters: !Counters,
    t: int(t),
    w: int(w),
    column: int(c)
):<!wrt> bool =
    round(rows, scratch, counters, t, w, column, 1)
        andalso round(scratch, rows, counters, t, w, column, 256)
        andalso round(rows, scratch, counters, t, w, column, WORD16_MODULUS)
        andalso round(scratch, rows, counters, t, w, column, 16777216)

(* The key bytes of a round set: three for Unicode scalars, four for whole 32-bit words. *)
datatype KeyBytes =
    | ScalarKeys of ()
    | WordKeys of ()

fn with_scratch{n,t,w,c:nat | n <= SZ_MAX; 4 * t <= n; c < w}(
    rows: !BufN(n),
    t: int(t),
    w: int(w),
    column: int(c),
    keys: KeyBytes
):<1> bool = let
    val scratch = bufn_make(4 * t + 4)
    val scratch_capacity = bufn_capacity(scratch) (* its type states 4 * t + 4 <= SZ_MAX *)
    val counters = bufn_make(1024)
    val ok = (
        case+ keys of
        | WordKeys() => rounds4(rows, scratch, counters, t, w, column)
        | ScalarKeys() => rounds3(rows, scratch, counters, t, w, column)
    ): bool
    val () = bufn_free(scratch)
    val () = bufn_free(counters)
in
    ok
end

(* The table's t = count * width words: count <= count * width (width >= 1) and the bytes fit the
   rows owner, whose capacity is at most SZ_MAX, so the product is at most 2^28 and fits. *)
fn sorted{n:nat}{c,w,k:nat | 1 <= w; w <= 4; k < w; 4 * (c * w) <= n}(
    rows: !BufN(n),
    count: int(c),
    width: int(w),
    key_column: int(k),
    keys: KeyBytes
):<1> bool = let
    val capacity = bufn_capacity(rows) (* its type states n <= SZ_MAX *)
    prval pw = mul_make{c,w - 1}()
    prval () = mul_nat_nat_nat(pw)
    prval () = mul_elim(pw)
    val (pf | t) = arith_mul_bounded{268435455,4}(count, width)
    prval () = mul_nat_nat_nat(pf)
    prval () = mul_elim(pf)
in
    with_scratch(rows, t, width, key_column, keys)
end

implement unicode_rows_sort(rows, count, width, key_column) =
    sorted(rows, count, width, key_column, ScalarKeys())

implement word_rows_sort(rows, count, width, key_column) =
    sorted(rows, count, width, key_column, WordKeys())
