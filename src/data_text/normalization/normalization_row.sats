staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/normalization/normalization_types.sats"

fn normalization_kind_code(kind: DecompositionKind):<> [c:nat | c <= 2] int(c)
fun normalization_has_mapping(kind: DecompositionKind):<> bool
fun normalization_is_canonical(kind: DecompositionKind):<> bool
(* The module's one gate from stored or parsed values to a NormalizationRow: the values of the nine
   fields (each a 32-bit int), checked once against the range its field has. @(false, default row)
   when any is outside it: the row is then meaningless and its owner rejects (the loader, the
   draft reader and the source parser each say what that means for them). The two faces below
   differ only in how they receive the kind and the flag. *)
fun normalization_row_fields(
    cp: I32,
    ccc: I32,
    kind: DecompositionKind,
    offset: I32,
    count: I32,
    depth: I32,
    canonical: I32,
    compatibility: I32,
    excluded: bool
):<!wrt> @(bool, NormalizationRow)
(* The same for the nine words of a stored row, kind and flag as their codes (0..2, 0..1). *)
fun normalization_row_words(
    cp: I32,
    ccc: I32,
    kind: I32,
    offset: I32,
    count: I32,
    depth: I32,
    canonical: I32,
    compatibility: I32,
    excluded: I32
):<!wrt> @(bool, NormalizationRow)
(* A row occupies NORMALIZATION_ROW_WORDS (9) consecutive words from word w; the
   capacity c (a size) covers all 9, so the nine words are read proven and parsed by the gate. *)
fun normalization_row_read{c,w:nat | 4 * w + 36 <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    w: int(w)
):<!wrt> @(bool, NormalizationRow)
fun normalization_row_write{c,w:nat | 4 * w + 36 <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    w: int(w),
    row: NormalizationRow
):<!wrt> void
(* Binary search of the n rows (from word 0) for scalar cp; ~1 when absent, else the row index. *)
fn normalization_row_search{c,n:nat | 36 * n <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    n: int(n),
    cp: int
):<1> [k:int | k >= ~1; k < n] int(k)
fun normalization_default_row(cp: I32):<!wrt> NormalizationRow
fun normalization_scalar_valid(cp: int):<1> bool
