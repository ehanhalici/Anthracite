(* Proven word offsets into the loaded table's typed word array: its w words cover the header,
   r rows, m mapping words, p pairs (norm_body) and the dense index after them (norm_words), and
   w <= SZ_MAX, so every offset below is a proven index and every word read is an I32. Included
   by the structure validator and the data module (after foundation/arith_strict.hats). *)
fn table_word{l:addr}{w,i:nat | i < w}(a: !NormWords(l, w), i: int(i)):<> I32 =
    arrayptr_get_at<I32>(a, g1int2uint_int_size(i))

fn row_field
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {i:nat | i < r}
    {f:nat | f < 9}
(a: !NormWords(l, w), r: int(r), m: int(m), p: int(p), i: int(i), f: int(f)):<> I32 =
    table_word(a, 8 + 9 * i + f)

fn mapping_word{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{k:nat | k < m}(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k)
):<> I32 = table_word(a, 8 + 9 * r + k)

fn pair_word
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {k:nat | k < p}
    {f:nat | f < 3}
(a: !NormWords(l, w), r: int(r), m: int(m), p: int(p), k: int(k), f: int(f)):<> I32 =
    table_word(a, 8 + 9 * r + m + 3 * k + f)

fn row_read{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{i:nat | i < r}(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i)
): NormalizationRow =
    @{
        cp = row_field(a, r, m, p, i, 0),
        ccc = row_field(a, r, m, p, i, 1),
        kind = normalization_kind_of(row_field(a, r, m, p, i, 2)),
        offset = row_field(a, r, m, p, i, 3),
        count = row_field(a, r, m, p, i, 4),
        depth = row_field(a, r, m, p, i, 5),
        canonical = row_field(a, r, m, p, i, 6),
        compatibility = row_field(a, r, m, p, i, 7),
        excluded = row_field(a, r, m, p, i, 8) > 0
    }
