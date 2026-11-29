#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_data.sats"
#include "foundation/nat_ix.hats"

#include "data_text/normalization/normalization_table_words.hats"

fun dense_word{c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}{s:nat | s < UNICODE_DENSE_SCALARS}(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    s: int(s)
): int = bufn_get32(b, 8 + 9 * r + m + 3 * p + s)

(* Rows are sorted by scalar: binary search over [low, high). *)
fun row_search
    {c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}
    {low,high:nat | low <= high; high <= r}
    .<high-low>.
(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    cp: int,
    low: int(low),
    high: int(high)
): [k:int | k >= ~1; k < r] int(k) =
    if low >= high then
        ~1
    else let
        val mid = low + (high - low) / 2
    in
        let
            val value = row_field(b, r, m, p, mid, 0)
        in
            if ilt(cp, value) then
                row_search(b, r, m, p, cp, low, mid)
            else if igt(cp, value) then
                row_search(b, r, m, p, cp, mid + 1, high)
            else
                mid
        end
    end

(* The dense row index is a cache of the binary search: an entry outside [0, r)
   other than the cleared ~1 is not trusted and the search answers instead. *)
fun dense_row{c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}{s:nat | s < UNICODE_DENSE_SCALARS}(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    s: int(s)
): [k:int | k >= ~1; k < r] int(k) = let
    val w = airlock_int(dense_word(b, r, m, p, s))
in
    if w < 0 then
        ~1
    else if w < r then
        w
    else
        row_search(b, r, m, p, s, 0, r)
end

fun row_of{c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    cp: int
): [k:int | k >= ~1; k < r] int(k) = let
    val s = airlock_int(cp)
in
    if s >= 0 then (
        if s < UNICODE_DENSE_SCALARS then
            dense_row(b, r, m, p, s)
        else
            row_search(b, r, m, p, cp, 0, r)
    ) else
        row_search(b, r, m, p, cp, 0, r)
end

(* Pairs are sorted by (left, right). *)
fun pair_search
    {c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}
    {low,high:nat | low <= high; high <= p}
    .<high-low>.
(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    left: int,
    right: int,
    low: int(low),
    high: int(high)
): [r:int | r >= ~1] int(r) =
    if low >= high then
        ~1
    else let
        val mid = low + (high - low) / 2
    in
        let
            val first = pair_word(b, r, m, p, mid, 0)
            val second = pair_word(b, r, m, p, mid, 1)
            val smaller = ilt(left, first) orelse (ieq(left, first) andalso ilt(right, second))
            val larger = igt(left, first) orelse (ieq(left, first) andalso igt(right, second))
        in
            if smaller then
                pair_search(b, r, m, p, left, right, low, mid)
            else if larger then
                pair_search(b, r, m, p, left, right, mid + 1, high)
            else let
                val w = airlock_int(pair_word(b, r, m, p, mid, 2))
            in
                if w >= 0 then w else ~1
            end
        end
    end

(* ---- load: dense row index after the validated words ---- *)
fun dense_clear
    {c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}
    {s:nat | s <= UNICODE_DENSE_SCALARS}
    .<UNICODE_DENSE_SCALARS-s>.
(b: !BufN(c), r: int(r), m: int(m), p: int(p), s: int(s)): void =
    if s < UNICODE_DENSE_SCALARS then let
        val () = bufn_set32(b, 8 + 9 * r + m + 3 * p + s, ~1)
    in
        dense_clear(b, r, m, p, s + 1)
    end else
        ()

(* Rows ascend by scalar, so the dense ones come first. *)
fun dense_rows{c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}{i:nat | i <= r} .<r-i>. (
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i)
): void =
    if i >= r then
        ()
    else let
        val s = airlock_int(row_field(b, r, m, p, i, 0))
    in
        if s < 0 then
            ()
        else if s >= UNICODE_DENSE_SCALARS then
            ()
        else let
            val () = bufn_set32(b, 8 + 9 * r + m + 3 * p + s, i)
        in
            dense_rows(b, r, m, p, i + 1)
        end
    end

#define HANGUL_V_FIRST 4449
(* The smallest second scalar over the k..p-1 pairs, starting from acc (the Hangul vowel base). *)
fun second_min{c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}{k:nat | k <= p} .<p-k>. (
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k),
    acc: int
): int =
    if k >= p then
        acc
    else
        second_min(b, r, m, p, k + 1, imin(acc, pair_word(b, r, m, p, k, 1)))

(* Room for the dense row index after the table's words: its byte length, rounded down to
   whole words, plus one word per dense scalar. *)
fun grown(b0: Buf): Buf = let
    val indexed = buf_index_open(b0)
    val len = bufn_len(indexed)
    var b: Buf = buf_index_close(indexed)
    val () = buf_extend(b, 4 * (len / 4) + 4 * UNICODE_DENSE_SCALARS)
in
    b
end

fun indexed{c,r,m,p:nat}(
    b: BufN(c),
    header: NormalizationHeader,
    r: int(r),
    m: int(m),
    p: int(p)
): NormalizationLoad =
    if bufn_capacity(b) >= 4 * (8 + 9 * r + m + 3 * p + UNICODE_DENSE_SCALARS) then let
        val () = dense_clear(b, r, m, p, 0)
        val () = dense_rows(b, r, m, p, 0)
    in
        NormalizationLoaded(NormalizationData(
            b,
            header,
            r,
            m,
            p,
            second_min(b, r, m, p, 0, HANGUL_V_FIRST)
        ))
    end else let
        val () = bufn_free(b)
    in
        NormalizationRejected(NormLength())
    end

(* A negative header count is not a table: rejected, never clamped to 0. *)
fun header_rejected(bytes: Buf): NormalizationLoad = let
    val () = buf_free(bytes)
in
    NormalizationRejected(NormHeader())
end

implement normalization_data_open(bytes, header) =
    case+ nat_ix(header.rows) of
    | ~None_vt() => header_rejected(bytes)
    | ~Some_vt(r) => (
            case+ nat_ix(header.mappings) of
            | ~None_vt() => header_rejected(bytes)
            | ~Some_vt(m) => (
                    case+ nat_ix(header.pairs) of
                    | ~None_vt() => header_rejected(bytes)
                    | ~Some_vt(p) => indexed(buf_index_open(grown(bytes)), header, r, m, p)
                )
        )

(* ---- lookups ---- *)
implement normalization_header(data) = let
    val+ NormalizationData(_, header, _, _, _, _) = data
in
    header
end

implement normalization_row_total(data) = let
    val+ NormalizationData(_, _, r, _, _, _) = data
in
    r
end

implement normalization_pair_total(data) = let
    val+ NormalizationData(_, _, _, _, p, _) = data
in
    p
end

fun dense_match
    {c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}
    {s:nat | s <= UNICODE_DENSE_SCALARS}
    .<UNICODE_DENSE_SCALARS-s>.
(b: !BufN(c), r: int(r), m: int(m), p: int(p), s: int(s)): bool =
    if s < UNICODE_DENSE_SCALARS then
        ieq(dense_word(b, r, m, p, s), row_search(b, r, m, p, s, 0, r))
            andalso dense_match(b, r, m, p, s + 1)
    else
        true

implement normalization_dense_match(data) = let
    val+ NormalizationData(b, _, r, m, p, _) = data
in
    dense_match(b, r, m, p, 0)
end

implement normalization_info(data, cp) = let
    val+ NormalizationData(b, _, r, m, p, _) = data
    val row = row_of(b, r, m, p, cp)
in
    if row < 0 then
        normalization_leaf_info(cp)
    else
        row_read(b, r, m, p, row)
end

implement normalization_row_at(data, i) = let
    val+ NormalizationData(b, _, r, m, p, _) = data
    val k = airlock_int(i)
in
    if k < 0 then
        @(false, normalization_default_row(0))
    else if k < r then
        @(true, row_read(b, r, m, p, k))
    else
        @(false, normalization_default_row(0))
end

implement normalization_mapping_at(data, index) = let
    val+ NormalizationData(b, _, r, m, p, _) = data
    val k = airlock_int(index)
in
    if k < 0 then
        @(false, 0)
    else if k < m then
        @(true, mapping_word(b, r, m, p, k))
    else
        @(false, 0)
end

implement normalization_pair_at(data, i) = let
    val+ NormalizationData(b, _, r, m, p, _) = data
    val k = airlock_int(i)
in
    if k < 0 then
        @(false, @{left = 0, right = 0, composite = 0})
    else if k < p then
        @(
            true,
            @{
                left = pair_word(b, r, m, p, k, 0),
                right = pair_word(b, r, m, p, k, 1),
                composite = pair_word(b, r, m, p, k, 2)
            }
        )
    else
        @(false, @{left = 0, right = 0, composite = 0})
end

(* Words offset .. offset+n-1 of the mapping table, last first, to stack words q ..: the span is
   checked once against the mapping count, the n copies are proven. *)
fun push_words
    {c,r,m,p:nat | 4 * norm_words(r,m,p) <= c}
    {sc,sw,q,n,o,j:nat | 4 * sw <= sc; q + n <= sw; o + n <= m; j <= n}
    .<n-j>.
(
    b: !BufN(c),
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
        val () = bufn_set32(stack, q + j, mapping_word(b, r, m, p, o + n - 1 - j))
    in
        push_words(b, r, m, p, stack, sw, q, n, o, j + 1)
    end

implement normalization_push_mapping{c,sw,q,n}(data, stack, sw, q, n, offset) = let
    val+ NormalizationData(b, _, r, m, p, _) = data
    val o = airlock_int(offset)
in
    if o < 0 then
        false
    else if o + n <= m then let
        val () = push_words(b, r, m, p, stack, sw, q, n, o, 0)
    in
        true
    end else
        false
end

implement normalization_compose_pair(data, left, right) = let
    val+ NormalizationData(b, _, r, m, p, guard) = data
in
    if ilt(right, guard) then
        ~1
    else let
        val hangul = normalization_hangul_compose(left, right)
    in
        if ige(hangul, 0) then
            hangul
        else
            pair_search(b, r, m, p, left, right, 0, p)
    end
end

implement normalization_dispose(data) = let
    val+ ~NormalizationData(b, _, _, _, _, _) = data
in
    bufn_free(b)
end
