#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "foundation/sorted_search.hats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_row.sats"

implement normalization_kind_code(kind) =
    case+ kind of
    | NoMapping() => 0
    | CanonicalMapping() => 1
    | CompatibilityMapping() => 2

implement normalization_has_mapping(kind) =
    case+ kind of
    | NoMapping() => false
    | CanonicalMapping() => true
    | CompatibilityMapping() => true

implement normalization_is_canonical(kind) =
    case+ kind of
    | NoMapping() => false
    | CanonicalMapping() => true
    | CompatibilityMapping() => false

implement normalization_scalar_valid(cp) =
    not(cp >= UNICODE_SURROGATE_START andalso cp < UNICODE_SURROGATE_LIMIT)

implement normalization_scalar_word(words, w) = let
    val cp = bufn_get32(words, w)
in
    if cp < 0 then
        ~1
    else if cp > UNICODE_MAX_SCALAR then
        ~1
    else if normalization_scalar_valid(cp) then
        cp
    else
        ~1
end

(* The answer of the gate for a value outside a field's range. *)
fn rejected_row():<!wrt> @(bool, NormalizationRow) = @(false, normalization_default_row(0))

implement normalization_default_row(cp) =
    @{
        cp = cp,
        ccc = 0,
        kind = NoMapping(),
        offset = 0,
        count = 0,
        depth = 0,
        canonical = 1,
        compatibility = 1,
        excluded = false
    }

(* The kind of a stored code already known to be 0..2. *)
fn kind_of_code{c:nat | c <= 2}(code: int(c)):<> DecompositionKind =
    if code = 0 then
        NoMapping()
    else if code = 1 then
        CanonicalMapping()
    else
        CompatibilityMapping()

implement normalization_row_read(rows, w) = let
    val cp = bufn_get32(rows, w)
    val ccc = bufn_get32(rows, w + 1)
    val kind = bufn_get32(rows, w + 2)
    val offset = bufn_get32(rows, w + 3)
    val count = bufn_get32(rows, w + 4)
    val depth = bufn_get32(rows, w + 5)
    val canonical = bufn_get32(rows, w + 6)
    val compatibility = bufn_get32(rows, w + 7)
    val excluded = bufn_get32(rows, w + 8)
in
    if cp < 0 then
        rejected_row()
    else if cp > UNICODE_MAX_SCALAR then
        rejected_row()
    else if ccc < 0 then
        rejected_row()
    else if ccc > 255 then
        rejected_row()
    else if kind < 0 then
        rejected_row()
    else if kind > 2 then
        rejected_row()
    else if offset < 0 then
        rejected_row()
    else if offset > SZ_MAX_VALUE then
        rejected_row()
    else if count < 0 then
        rejected_row()
    else if count > SZ_MAX_VALUE then
        rejected_row()
    else if depth < ~1 then
        rejected_row()
    else if depth > NORMALIZATION_EXPANDED_LIMIT then
        rejected_row()
    else if canonical < ~1 then
        rejected_row()
    else if canonical > NORMALIZATION_EXPANDED_LIMIT then
        rejected_row()
    else if compatibility < ~1 then
        rejected_row()
    else if compatibility > NORMALIZATION_EXPANDED_LIMIT then
        rejected_row()
    else if excluded < 0 then
        rejected_row()
    else if excluded > 1 then
        rejected_row()
    else
        @(
            true,
            @{
                cp = cp,
                ccc = ccc,
                kind = kind_of_code(kind),
                offset = offset,
                count = count,
                depth = depth,
                canonical = canonical,
                compatibility = compatibility,
                excluded = excluded > 0
            }
        )
end

implement normalization_row_write(rows, w, row) = let
    val () = bufn_set32(rows, w, row.cp)
    val () = bufn_set32(rows, w + 1, row.ccc)
    val () = bufn_set32(rows, w + 2, normalization_kind_code(row.kind))
    val () = bufn_set32(rows, w + 3, row.offset)
    val () = bufn_set32(rows, w + 4, row.count)
    val () = bufn_set32(rows, w + 5, row.depth)
    val () = bufn_set32(rows, w + 6, row.canonical)
    val () = bufn_set32(rows, w + 7, row.compatibility)
in
    bufn_set32(rows, w + 8, (if row.excluded then 1 else 0): natLte(1))
end

(* The rows are sorted by scalar, word 0 of the nine words of a row. *)
implement normalization_row_search{c,n}(rows, n, cp) = let
    stadef fit = lam (k: int) => ROWS_HELD(36 * k, c)

    implement bsearch_rows$order<BufN(c),int(n)><fit> {m,i}(pf | rows, held, i, x) = let
        prval ROWS_HELD() = pf
        val key = bufn_get32(rows, 9 * i)
    in
        (* a word below 0 is no scalar: every key lies after it *)
        if key >= 0 then sorted_order_key(x, key) else SortedAfter()
    end
in
    bsearch_rows<BufN(c),int(n)><fit> {n}(ROWS_HELD() | rows, n, cp, 0, n)
end
