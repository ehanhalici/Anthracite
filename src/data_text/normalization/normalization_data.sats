staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_bounds.sats"

(* The table of the parsed arrays, with its dense row index and composition guard. *)
fun normalization_data_make{r,m,p:nat | r <= SZ_MAX; m <= SZ_MAX; p <= SZ_MAX}{lr,lm,lp:addr}(
    rows: arrayptr(NormalizationRowOf(m), lr, r),
    mappings: arrayptr(UnicodeScalar, lm, m),
    pairs: arrayptr(NormalizationPair, lp, p),
    expansion: NormExpansion,
    r: int(r),
    m: int(m),
    p: int(p)
):<1> NormalizationDataOf(m)
fun normalization_expansion_limit(data: !NormalizationData):<> NormExpansion
(* The row of scalar cp: the table's row, or the leaf row when the table has none. *)
fun normalization_info_of{m:nat}(
    data: !NormalizationDataOf(m),
    cp: UnicodeScalar
):<1> NormalizationRowOf(m)

(* The fields of scalar cp's row the engine reads, as the row has them. *)
typedef NormalizationEntryOf(m:int) = [o,c:nat | o + c <= m] @{
    ccc = NormCcc,
    kind = DecompositionKind,
    offset = int(o),
    count = int(c),
    canonical = NormCount,
    compatibility = NormCount
}

fun normalization_entry_of{m:nat}(
    data: !NormalizationDataOf(m),
    cp: UnicodeScalar
):<1> NormalizationEntryOf(m)
fun normalization_mapping_at{m,i:nat | i < m}(
    data: !NormalizationDataOf(m),
    index: int(i)
):<> UnicodeScalar
(* Writes the n mapping words from word offset to stack entries q..q+n-1, the last word first. *)
fun normalization_push_mapping{m,o,n:nat | o + n <= m}{sw,q:nat | q + n <= sw}{ls:addr}(
    data: !NormalizationDataOf(m),
    stack: !arrayptr(UnicodeScalar, ls, sw),
    sw: int(sw),
    q: int(q),
    n: int(n),
    offset: int(o)
):<!wrt> void
(* The composite of the pair (Hangul or table); ~1 when the pair does not compose. *)
fn normalization_compose_pair_of(
    data: !NormalizationData,
    left: UnicodeScalar,
    right: UnicodeScalar
):<1> UnicodeScalarRead
fun normalization_dispose(data: NormalizationData):<1> void
(* Contract check: the dense row index equals the binary search below UNICODE_DENSE_SCALARS. *)
fun normalization_dense_match(data: !NormalizationData):<1> bool
