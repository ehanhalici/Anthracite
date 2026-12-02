#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_data.sats"
#include "data_text/normalization/normalization_word.hats"
#include "data_text/normalization/normalization_table_words.hats"

(* The module's one gate for an int handed in plain (a scalar or an index whose callers do not
   index it yet): lifted here, once. airlock_int states nothing, so every use below still tests
   the range it needs before indexing. *)
fn plain_gate(x: int):<> [v:int] int(v) = airlock_int(x)

fn dense_word
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {s:nat | s < UNICODE_DENSE_SCALARS}
(a: !NormWords(l, w), r: int(r), m: int(m), p: int(p), s: int(s)):<> I32 =
    table_word(a, 8 + 9 * r + m + 3 * p + s)

(* Rows are sorted by scalar: binary search over [low, high). *)
fun row_search
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {low,high:nat | low <= high; high <= r}
    .<high-low>.
(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    cp: int,
    low: int(low),
    high: int(high)
):<> [k:int | k >= ~1; k < r] int(k) =
    if low >= high then
        ~1
    else let
        val mid = low + half(high - low)
        val value = row_field(a, r, m, p, mid, 0)
    in
        if cp < value then
            row_search(a, r, m, p, cp, low, mid)
        else if cp > value then
            row_search(a, r, m, p, cp, mid + 1, high)
        else
            mid
    end

(* The dense row index is a cache of the binary search: an entry outside [0, r)
   other than the cleared ~1 is not trusted and the search answers instead. *)
fn dense_row
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {s:nat | s < UNICODE_DENSE_SCALARS}
(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    s: int(s)
):<> [k:int | k >= ~1; k < r] int(k) = let
    val k = dense_word(a, r, m, p, s)
in
    if k < 0 then
        ~1
    else if k < r then
        k
    else
        row_search(a, r, m, p, s, 0, r)
end

fn row_of{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{v:int}(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    cp: int(v)
):<> [k:int | k >= ~1; k < r] int(k) =
    if cp >= 0 then (
        if cp < UNICODE_DENSE_SCALARS then
            dense_row(a, r, m, p, cp)
        else
            row_search(a, r, m, p, cp, 0, r)
    ) else
        row_search(a, r, m, p, cp, 0, r)

(* Pairs are sorted by (left, right). *)
fun pair_search
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {low,high:nat | low <= high; high <= p}
    .<high-low>.
(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    left: int,
    right: int,
    low: int(low),
    high: int(high)
):<> [c:int | c >= ~1] int(c) =
    if low >= high then
        ~1
    else let
        val mid = low + half(high - low)
        val first = pair_word(a, r, m, p, mid, 0)
        val second = pair_word(a, r, m, p, mid, 1)
    in
        if left < first then
            pair_search(a, r, m, p, left, right, low, mid)
        else if left > first then
            pair_search(a, r, m, p, left, right, mid + 1, high)
        else if right < second then
            pair_search(a, r, m, p, left, right, low, mid)
        else if right > second then
            pair_search(a, r, m, p, left, right, mid + 1, high)
        else let
            val c = pair_word(a, r, m, p, mid, 2)
        in
            if c >= 0 then c else ~1
        end
    end

(* ---- load: the validated words are copied once into the typed array, then the dense row
   index after them is built ---- *)
fun words_copy{c,b,i:nat | 4 * b <= c; c <= SZ_MAX; i <= b}{l:addr}{w:nat | b <= w} .<b-i>. (
    raw: !BufN(c),
    a: !NormWords(l, w),
    b: int(b),
    i: int(i)
): void =
    if i >= b then
        ()
    else let
        val () = arrayptr_set_at<I32>(a, g1int2uint_int_size(i), norm_raw_word(raw, i))
    in
        words_copy(raw, a, b, i + 1)
    end

fun dense_clear
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {s:nat | s <= UNICODE_DENSE_SCALARS}
    .<UNICODE_DENSE_SCALARS-s>.
(a: !NormWords(l, w), r: int(r), m: int(m), p: int(p), s: int(s)): void =
    if s < UNICODE_DENSE_SCALARS then let
        val () = arrayptr_set_at<I32>(a, g1int2uint_int_size(8 + 9 * r + m + 3 * p + s), ~1)
    in
        dense_clear(a, r, m, p, s + 1)
    end else
        ()

(* Rows ascend by scalar, so the dense ones come first. *)
fun dense_rows{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{i:nat | i <= r} .<r-i>. (
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i)
): void =
    if i >= r then
        ()
    else let
        val s = row_field(a, r, m, p, i, 0)
    in
        if s < 0 then
            ()
        else if s >= UNICODE_DENSE_SCALARS then
            ()
        else let
            val () = arrayptr_set_at<I32>(a, g1int2uint_int_size(8 + 9 * r + m + 3 * p + s), i)
        in
            dense_rows(a, r, m, p, i + 1)
        end
    end

#define HANGUL_V_FIRST 4449
(* The smallest second scalar over the k..p-1 pairs, starting from acc (the Hangul vowel base). *)
fun second_min{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{k:nat | k <= p} .<p-k>. (
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k),
    acc: int
): int =
    if k >= p then
        acc
    else
        second_min(a, r, m, p, k + 1, imin(acc, pair_word(a, r, m, p, k, 1)))

(* The b = norm_body(r,m,p) words of a table whose length holds them, with the dense index. *)
fun indexed{c,b,r,m,p:nat | 4 * b <= c; c <= SZ_MAX; b == norm_body(r,m,p)}(
    raw: BufN(c),
    header: NormalizationHeader,
    b: int(b),
    r: int(r),
    m: int(m),
    p: int(p)
): NormalizationLoad = let
    val w = b + UNICODE_DENSE_SCALARS
    val a = mem_array_make_elt<I32>(g1int2uint_int_size(w), 0)
    val () = words_copy(raw, a, b, 0)
    val () = bufn_free(raw)
    val () = dense_clear(a, r, m, p, 0)
    val () = dense_rows(a, r, m, p, 0)
    val guard = second_min(a, r, m, p, 0, HANGUL_V_FIRST)
in
    NormalizationLoaded(NormalizationData(a, w, header, r, m, p, guard))
end

fn too_short{c:nat}(raw: BufN(c)): NormalizationLoad = let
    val () = bufn_free(raw)
in
    NormalizationRejected(NormLength())
end

(* The words of the header's counts must fit the length (the header validator checked that the
   counts tile it exactly; this is the bound the copy is proven against). *)
fn sized{c:nat | c <= SZ_MAX}{r,m,p:nat}(
    raw: BufN(c),
    header: NormalizationHeader,
    r: int(r),
    m: int(m),
    p: int(p)
): NormalizationLoad = let
    val words = bufn_len(raw) / 4
in
    if words < 8 then
        too_short(raw)
    else if r > (words - 8) / 9 then
        too_short(raw)
    else let
        val rest = words - 8 - 9 * r
    in
        if m > rest then
            too_short(raw)
        else if p > (rest - m) / 3 then
            too_short(raw)
        else
            indexed(raw, header, 8 + 9 * r + m + 3 * p, r, m, p)
    end
end

(* A negative header count is not a table: rejected, never clamped to 0. *)
fn header_rejected(bytes: Buf): NormalizationLoad = let
    val () = buf_free(bytes)
in
    NormalizationRejected(NormHeader())
end

implement normalization_data_open(bytes, header) = let
    val r = header.rows
    val m = header.mappings
    val p = header.pairs
in
    if r < 0 then
        header_rejected(bytes)
    else if m < 0 then
        header_rejected(bytes)
    else if p < 0 then
        header_rejected(bytes)
    else
        sized(buf_index_open(bytes), header, r, m, p)
end

(* ---- lookups ---- *)
implement normalization_header(data) = let
    val+ NormalizationData(_, _, header, _, _, _, _) = data
in
    header
end

implement normalization_row_total(data) = let
    val+ NormalizationData(_, _, _, r, _, _, _) = data
in
    r
end

implement normalization_pair_total(data) = let
    val+ NormalizationData(_, _, _, _, _, p, _) = data
in
    p
end

fun dense_match
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {s:nat | s <= UNICODE_DENSE_SCALARS}
    .<UNICODE_DENSE_SCALARS-s>.
(a: !NormWords(l, w), r: int(r), m: int(m), p: int(p), s: int(s)): bool =
    if s < UNICODE_DENSE_SCALARS then
        dense_word(a, r, m, p, s) = row_search(a, r, m, p, s, 0, r)
            andalso dense_match(a, r, m, p, s + 1)
    else
        true

implement normalization_dense_match(data) = let
    val+ NormalizationData(a, _, _, r, m, p, _) = data
in
    dense_match(a, r, m, p, 0)
end

implement normalization_info_of(data, cp) = let
    val+ NormalizationData(a, _, _, r, m, p, _) = data
    val row = row_of(a, r, m, p, cp)
in
    if row < 0 then
        normalization_leaf_info_of(cp)
    else
        row_read(a, r, m, p, row)
end

(* A scalar without a table row: a leaf, or a Hangul syllable of two or three jamo. *)
fn leaf_entry{v:int}(cp: int(v)):<> NormalizationEntry = let
    val parts = normalization_hangul_parts_of(cp)
    val n = parts.count
    val size = if n = 0 then 1 else n
in
    @{ccc = 0, kind = NoMapping(), offset = 0, count = 0, canonical = size, compatibility = size}
end

fn entry_read{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{i:nat | i < r}(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i)
): NormalizationEntry =
    @{
        ccc = row_field(a, r, m, p, i, 1),
        kind = normalization_kind_of(row_field(a, r, m, p, i, 2)),
        offset = row_field(a, r, m, p, i, 3),
        count = row_field(a, r, m, p, i, 4),
        canonical = row_field(a, r, m, p, i, 6),
        compatibility = row_field(a, r, m, p, i, 7)
    }

implement normalization_entry_of(data, cp) = let
    val+ NormalizationData(a, _, _, r, m, p, _) = data
    val row = row_of(a, r, m, p, cp)
in
    if row < 0 then
        leaf_entry(cp)
    else
        entry_read(a, r, m, p, row)
end

implement normalization_entry(data, cp) = normalization_entry_of(data, plain_gate(cp))

implement normalization_info(data, cp) = normalization_info_of(data, plain_gate(cp))

implement normalization_row_at(data, i) = let
    val+ NormalizationData(a, _, _, r, m, p, _) = data
    val k = plain_gate(i)
in
    if k < 0 then
        @(false, normalization_default_row(0))
    else if k < r then
        @(true, row_read(a, r, m, p, k))
    else
        @(false, normalization_default_row(0))
end

implement normalization_row_count(data, i) = let
    val+ NormalizationData(a, _, _, r, m, p, _) = data
    val k = plain_gate(i)
in
    if k < 0 then
        ~1
    else if k < r then let
        val count = row_field(a, r, m, p, k, 4)
    in
        if count >= 0 then count else ~1
    end else
        ~1
end

implement normalization_mapping_read(data, index) = let
    val+ NormalizationData(a, _, _, r, m, p, _) = data
    val k = plain_gate(index)
in
    if k < 0 then
        ~1
    else if k < m then let
        val v = mapping_word(a, r, m, p, k)
    in
        if v >= 0 then v else ~1
    end else
        ~1
end

implement normalization_pair_at(data, i) = let
    val+ NormalizationData(a, _, _, r, m, p, _) = data
    val k = plain_gate(i)
in
    if k < 0 then
        @(false, @{left = 0, right = 0, composite = 0})
    else if k < p then
        @(
            true,
            @{
                left = pair_word(a, r, m, p, k, 0),
                right = pair_word(a, r, m, p, k, 1),
                composite = pair_word(a, r, m, p, k, 2)
            }
        )
    else
        @(false, @{left = 0, right = 0, composite = 0})
end

(* Words offset .. offset+n-1 of the mapping table, last first, to stack words q ..: the span is
   checked once against the mapping count, the n copies are proven. *)
fun push_words
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {sc,sw,q,n,o,j:nat | 4 * sw <= sc; q + n <= sw; o + n <= m; j <= n}
    .<n-j>.
(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    stack: !BufN(sc),
    sw: int(sw),
    q: int(q),
    n: int(n),
    o: int(o),
    j: int(j)
): void =
    if j >= n then
        ()
    else let
        (* q + j, written below its bound sw (the capacity sc has no static upper bound). *)
        val at = sw - ((sw - q) - j)
        val () = bufn_set32(stack, at, mapping_word(a, r, m, p, o + (n - 1 - j)))
    in
        push_words(a, r, m, p, stack, sw, q, n, o, j + 1)
    end

implement normalization_push_mapping{c,sw,q,n}(data, stack, sw, q, n, offset) = let
    val+ NormalizationData(a, _, _, r, m, p, _) = data
    val o = plain_gate(offset)
in
    if o < 0 then
        false
    else if o > m then
        false
    else if n <= m - o then let
        val () = push_words(a, r, m, p, stack, sw, q, n, o, 0)
    in
        true
    end else
        false
end

implement normalization_compose_pair(data, left, right) = let
    val+ NormalizationData(a, _, _, r, m, p, guard) = data
in
    if ilt(right, guard) then
        ~1
    else let
        val hangul = normalization_hangul_compose(left, right)
    in
        if hangul >= 0 then
            hangul
        else
            pair_search(a, r, m, p, left, right, 0, p)
    end
end

implement normalization_dispose(data) = let
    val+ ~NormalizationData(a, w, _, _, _, _, _) = data
in
    mem_array_free<I32>(a, g1int2uint_int_size(w))
end
