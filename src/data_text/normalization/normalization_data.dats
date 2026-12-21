#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_data.sats"
#include "foundation/sorted_search.hats"

vtypedef Rows(l:addr,m:int,r:int) = arrayptr(NormalizationRowOf(m), l, r)
vtypedef Scalars(l:addr,m:int) = arrayptr(UnicodeScalar, l, m)
vtypedef Pairs(l:addr,p:int) = arrayptr(NormalizationPair, l, p)
vtypedef Dense(l:addr,r:int) = arrayptr(NormRowIx(r), l, UNICODE_DENSE_SCALARS)

fn row_get{m,r:nat}{k:nat | k < r}{l:addr}(
    rows: !Rows(l, m, r),
    k: int(k)
):<> NormalizationRowOf(m) = arrayptr_get_at<NormalizationRowOf(m)>(rows, g1int2uint_int_size(k))

fn pair_get{l:addr}{p,k:nat | k < p}(pairs: !Pairs(l, p), k: int(k)):<> NormalizationPair =
    arrayptr_get_at<NormalizationPair>(pairs, g1int2uint_int_size(k))

(* Rows are sorted by scalar: binary search. *)
fn row_search{m,r:nat | r <= SZ_MAX}{l:addr}(
    rows: !Rows(l, m, r),
    r: int(r),
    cp: UnicodeScalar
):<1> NormRowIx(r) = let
    stadef fit = lam (k: int) => ROWS_HELD(k, r)

    implement bsearch_rows$order<Rows(l,m,r),int(r)><fit> {n,i}(pf | rows, held, i, x) = let
        prval ROWS_HELD() = pf
        val row = row_get{m,r}{i}(rows, i)
    in
        sorted_order_key(x, row.cp)
    end
in
    bsearch_rows<Rows(l,m,r),int(r)><fit> {r}(ROWS_HELD() | rows, r, cp, 0, r)
end

fn row_of{m,r:nat | r <= SZ_MAX}{l,ld:addr}(
    rows: !Rows(l, m, r),
    dense: !Dense(ld, r),
    r: int(r),
    cp: UnicodeScalar
):<1> NormRowIx(r) =
    if cp < UNICODE_DENSE_SCALARS then
        arrayptr_get_at<NormRowIx(r)>(dense, g1int2uint_int_size(cp))
    else
        row_search{m,r}(rows, r, cp)

(* Pairs are sorted by (left, right). *)
fun pair_search{l:addr}{p:nat | p <= SZ_MAX}{low,high:nat | low <= high; high <= p} .<high-low>. (
    pairs: !Pairs(l, p),
    left: UnicodeScalar,
    right: UnicodeScalar,
    low: int(low),
    high: int(high)
):<> UnicodeScalarRead =
    if low >= high then
        ~1
    else let
        val mid = low + half(high - low)
        val pair = pair_get(pairs, mid)
    in
        if left < pair.left then
            pair_search(pairs, left, right, low, mid)
        else if left > pair.left then
            pair_search(pairs, left, right, mid + 1, high)
        else if right < pair.right then
            pair_search(pairs, left, right, low, mid)
        else if right > pair.right then
            pair_search(pairs, left, right, mid + 1, high)
        else
            pair.composite
    end

(* ---- load: the dense row index and the composition guard of the parsed arrays ---- *)
(* Rows ascend by scalar, so the dense ones come first. *)
fun dense_rows{m,r,i:nat | i <= r; r <= SZ_MAX}{l,ld:addr} .<r-i>. (
    rows: !Rows(l, m, r),
    dense: !Dense(ld, r),
    r: int(r),
    i: int(i)
):<!wrt> void =
    if i >= r then
        ()
    else let
        val row = row_get{m,r}{i}(rows, i)
        val s = row.cp
    in
        if s >= UNICODE_DENSE_SCALARS then
            ()
        else let
            val () = arrayptr_set_at<NormRowIx(r)>(dense, g1int2uint_int_size(s), i)
        in
            dense_rows{m,r,i + 1}(rows, dense, r, i + 1)
        end
    end

#define HANGUL_V_FIRST 4449
(* The smallest second scalar over the k..p-1 pairs, starting from acc (the Hangul vowel base). *)
fun second_min{l:addr}{p,k:nat | k <= p; p <= SZ_MAX} .<p-k>. (
    pairs: !Pairs(l, p),
    p: int(p),
    k: int(k),
    acc: UnicodeScalar
):<> UnicodeScalar =
    if k >= p then
        acc
    else let
        val pair = pair_get(pairs, k)
        val right = pair.right
    in
        second_min(pairs, p, k + 1, if right < acc then right else acc)
    end

implement normalization_data_make{r,m,p}(rows, mappings, pairs, expansion, r, m, p) = let
    val dense = mem_array_make_elt<NormRowIx(r)>(g1int2uint_int_size(UNICODE_DENSE_SCALARS), ~1)
    val () = dense_rows{m,r,0}(rows, dense, r, 0)
    val guard = second_min(pairs, p, 0, HANGUL_V_FIRST)
in
    NormalizationData(rows, mappings, pairs, dense, expansion, r, m, p, guard)
end

(* ---- lookups ---- *)
implement normalization_expansion_limit(data) = let
    val+ NormalizationData(_, _, _, _, expansion, _, _, _, _) = data
in
    expansion
end

fun dense_match
    {m,r,s:nat | r <= SZ_MAX; s <= UNICODE_DENSE_SCALARS}
    {l,ld:addr}
    .<UNICODE_DENSE_SCALARS-s>.
(rows: !Rows(l, m, r), dense: !Dense(ld, r), r: int(r), s: int(s)):<1> bool =
    if s < UNICODE_DENSE_SCALARS then
        arrayptr_get_at<NormRowIx(r)>(dense, g1int2uint_int_size(s)) = row_search{m,r}(rows, r, s)
            andalso dense_match{m,r,s + 1}(rows, dense, r, s + 1)
    else
        true

implement normalization_dense_match(data) = let
    val+ NormalizationData{m}{r,p}(rows, _, _, dense, _, r, _, _, _) = data
in
    dense_match{m,r,0}(rows, dense, r, 0)
end

implement normalization_info_of{m}(data, cp) = let
    val+ NormalizationData{m}{r,p}(rows, _, _, dense, _, r, _, _, _) = data
    val k = row_of{m,r}(rows, dense, r, cp)
in
    if k < 0 then
        normalization_leaf_info_of{m}(cp)
    else
        row_get{m,r}(rows, k)
end

(* A scalar without a table row: a leaf, or a Hangul syllable of two or three jamo. *)
fn leaf_entry{m:nat}(cp: UnicodeScalar):<> NormalizationEntryOf(m) = let
    val parts = normalization_hangul_parts_of(cp)
    val n = parts.count
    val size = if n = 0 then 1 else n
in
    @{ccc = 0, kind = NoMapping(), offset = 0, count = 0, canonical = size, compatibility = size}
end

fn entry_of_row{m:nat}(row: NormalizationRowOf(m)):<> NormalizationEntryOf(m) =
    @{
        ccc = row.ccc,
        kind = row.kind,
        offset = row.offset,
        count = row.count,
        canonical = row.canonical,
        compatibility = row.compatibility
    }

implement normalization_entry_of{m}(data, cp) = let
    val+ NormalizationData{m}{r,p}(rows, _, _, dense, _, r, _, _, _) = data
    val k = row_of{m,r}(rows, dense, r, cp)
in
    if k < 0 then
        leaf_entry{m}(cp)
    else
        entry_of_row{m}(row_get{m,r}(rows, k))
end

implement normalization_mapping_at(data, index) = let
    val+ NormalizationData(_, mappings, _, _, _, _, _, _, _) = data
in
    arrayptr_get_at<UnicodeScalar>(mappings, g1int2uint_int_size(index))
end

(* Words offset .. offset+n-1 of the mapping table, last first, to stack entries q ... *)
fun push_words
    {lm,ls:addr}
    {m,sw,q,n,o,j:nat | q + n <= sw; o + n <= m; m <= SZ_MAX; j <= n}
    .<n-j>.
(
    mappings: !Scalars(lm, m),
    stack: !Scalars(ls, sw),
    sw: int(sw),
    q: int(q),
    n: int(n),
    o: int(o),
    j: int(j)
):<!wrt> void =
    if j >= n then
        ()
    else let
        (* q + j, written below its bound sw (the stack has no static upper bound). *)
        val at = sw - ((sw - q) - j)
        val word = arrayptr_get_at<UnicodeScalar>(mappings, g1int2uint_int_size(o + (n - 1 - j)))
        val () = arrayptr_set_at<UnicodeScalar>(stack, g1int2uint_int_size(at), word)
    in
        push_words(mappings, stack, sw, q, n, o, j + 1)
    end

implement normalization_push_mapping(data, stack, sw, q, n, offset) = let
    val+ NormalizationData(_, mappings, _, _, _, _, _, _, _) = data
in
    push_words(mappings, stack, sw, q, n, offset, 0)
end

implement normalization_compose_pair_of(data, left, right) = let
    val+ NormalizationData(_, _, pairs, _, _, _, _, p, guard) = data
in
    if right < guard then
        ~1
    else let
        val hangul = normalization_hangul_compose_of(left, right)
    in
        if hangul >= 0 then
            hangul
        else
            pair_search(pairs, left, right, 0, p)
    end
end

fn dense_free{r:nat}{ld:addr}(dense: Dense(ld, r)):<1> void =
    mem_array_free<NormRowIx(r)>(dense, g1int2uint_int_size(UNICODE_DENSE_SCALARS))

implement normalization_dispose(data) = let
    val+ ~NormalizationData{m}{r,p}(rows, mappings, pairs, dense, _, r, m, p, _) = data
    val () = mem_array_free<NormalizationRowOf(m)>(rows, g1int2uint_int_size(r))
    val () = mem_array_free<UnicodeScalar>(mappings, g1int2uint_int_size(m))
    val () = mem_array_free<NormalizationPair>(pairs, g1int2uint_int_size(p))
in
    dense_free{r}(dense)
end
