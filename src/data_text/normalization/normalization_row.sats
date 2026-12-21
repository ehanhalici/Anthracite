staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"

fn normalization_kind_code(kind: DecompositionKind):<> [c:nat | c <= 2] int(c)
fun normalization_has_mapping(kind: DecompositionKind):<> bool
fun normalization_is_canonical(kind: DecompositionKind):<> bool
(* A row occupies NORMALIZATION_ROW_WORDS (9) consecutive words from word w; the
   capacity c (a size) covers all 9. This is the module's one gate from stored words to a
   NormalizationRow: every word is tested once against the range its field has (the kind 0..2 and
   the flag 0..1 by their codes). @(false, default row) when any is outside it: the row is then
   meaningless and its owner rejects (the loader and the draft reader each say what that means). *)
fun normalization_row_read{c,w:nat | 4 * w + 36 <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    w: int(w)
):<!wrt> @(bool, NormalizationRow)
fun normalization_row_write{c,w:nat | 4 * w + 36 <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    w: int(w),
    row: NormalizationRow
):<!wrt> void
(* Word w as a scalar value (no surrogate), ~1 when it is none. *)
fun normalization_scalar_word{c,w:nat | 4 * w + 4 <= c}(
    words: !BufN(c),
    w: int(w)
):<> UnicodeScalarRead
(* Binary search of the n rows (from word 0) for scalar cp; ~1 when absent, else the row index. *)
fn normalization_row_search{c,n:nat | 36 * n <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    n: int(n),
    cp: UnicodeScalar
):<1> [k:int | k >= ~1; k < n] int(k)
fun normalization_default_row(cp: UnicodeScalar):<!wrt> NormalizationRow
(* Not a surrogate. *)
fun normalization_scalar_valid(cp: UnicodeScalar):<> bool
