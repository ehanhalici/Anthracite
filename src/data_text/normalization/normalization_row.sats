staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/normalization/normalization_types.sats"

fun normalization_kind_of(code: int): DecompositionKind
fun normalization_kind_code(kind: DecompositionKind): [c:nat | c <= 2] int(c)
fun normalization_has_mapping(kind: DecompositionKind): bool
fun normalization_is_canonical(kind: DecompositionKind): bool
(* A row occupies NORMALIZATION_ROW_WORDS (9) consecutive words from word w; the
   capacity c (a size) covers all 9, so the nine fields are read and written proven. *)
fun normalization_row_read{c,w:nat | 4 * w + 36 <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    w: int(w)
): NormalizationRow
fun normalization_row_write{c,w:nat | 4 * w + 36 <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    w: int(w),
    row: NormalizationRow
): void
(* Binary search of the n rows (from word 0) for scalar cp; ~1 when absent, else the row index. *)
fun normalization_row_search{c,n:nat | 36 * n <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    n: int(n),
    cp: int
): [k:int | k >= ~1; k < n] int(k)
fun normalization_default_row(cp: int): NormalizationRow
fun normalization_scalar_valid(cp: int): bool
