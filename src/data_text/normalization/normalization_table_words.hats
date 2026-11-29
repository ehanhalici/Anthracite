(* Proven word offsets into a table whose capacity c covers the header, r rows,
   m mapping words and p pairs (norm_body); the loaded table also has the dense
   index after them, so these apply to it as well. Included by the structure
   validator and the data module. *)
fun row_field{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c}{i:nat | i < r}{f:nat | f < 9}(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i),
    f: int(f)
): int = bufn_get32(b, 8 + 9 * i + f)

fun mapping_word{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c}{k:nat | k < m}(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k)
): int = bufn_get32(b, 8 + 9 * r + k)

fun pair_word{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c}{k:nat | k < p}{f:nat | f < 3}(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k),
    f: int(f)
): int = bufn_get32(b, 8 + 9 * r + m + 3 * k + f)

fun row_read{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c}{i:nat | i < r}(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i)
): NormalizationRow =
    @{
        cp = row_field(b, r, m, p, i, 0),
        ccc = row_field(b, r, m, p, i, 1),
        kind = normalization_kind_of(row_field(b, r, m, p, i, 2)),
        offset = row_field(b, r, m, p, i, 3),
        count = row_field(b, r, m, p, i, 4),
        depth = row_field(b, r, m, p, i, 5),
        canonical = row_field(b, r, m, p, i, 6),
        compatibility = row_field(b, r, m, p, i, 7),
        excluded = igt(row_field(b, r, m, p, i, 8), 0)
    }
