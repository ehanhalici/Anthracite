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

(* Row i's nine words, parsed once by the row gate: @(false, _) when a word is outside the range
   of its field. *)
fn row_parsed{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{i:nat | i < r}(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i)
):<!wrt> @(bool, NormalizationRow) =
    normalization_row_words(
        row_field(a, r, m, p, i, 0),
        row_field(a, r, m, p, i, 1),
        row_field(a, r, m, p, i, 2),
        row_field(a, r, m, p, i, 3),
        row_field(a, r, m, p, i, 4),
        row_field(a, r, m, p, i, 5),
        row_field(a, r, m, p, i, 6),
        row_field(a, r, m, p, i, 7),
        row_field(a, r, m, p, i, 8)
    )
