#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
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
    ige(cp, 0)
        andalso ilt(cp, 1114112)
        andalso not(ige(cp, UNICODE_SURROGATE_START) andalso ile(cp, 57343))

(* The answer of the gate for a value outside a field's range. *)
fn rejected_row():<> @(bool, NormalizationRow) = @(false, normalization_default_row(0))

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

implement normalization_row_fields(
    cp,
    ccc,
    kind,
    offset,
    count,
    depth,
    canonical,
    compatibility,
    excluded
) =
    if ccc < 0 then
        rejected_row()
    else if ccc > 255 then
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
    else
        @(
            true,
            @{
                cp = cp,
                ccc = ccc,
                kind = kind,
                offset = offset,
                count = count,
                depth = depth,
                canonical = canonical,
                compatibility = compatibility,
                excluded = excluded
            }
        )

(* The kind of a stored code already known to be 0..2. *)
fn kind_of_code{c:nat | c <= 2}(code: int(c)):<> DecompositionKind =
    if code = 0 then
        NoMapping()
    else if code = 1 then
        CanonicalMapping()
    else
        CompatibilityMapping()

implement normalization_row_words(
    cp,
    ccc,
    kind,
    offset,
    count,
    depth,
    canonical,
    compatibility,
    excluded
) =
    if kind < 0 then
        rejected_row()
    else if kind > 2 then
        rejected_row()
    else if excluded < 0 then
        rejected_row()
    else if excluded > 1 then
        rejected_row()
    else
        normalization_row_fields(
            cp,
            ccc,
            kind_of_code(kind),
            offset,
            count,
            depth,
            canonical,
            compatibility,
            excluded > 0
        )

implement normalization_row_read(rows, w) =
    normalization_row_words(
        bufn_get32(rows, w),
        bufn_get32(rows, w + 1),
        bufn_get32(rows, w + 2),
        bufn_get32(rows, w + 3),
        bufn_get32(rows, w + 4),
        bufn_get32(rows, w + 5),
        bufn_get32(rows, w + 6),
        bufn_get32(rows, w + 7),
        bufn_get32(rows, w + 8)
    )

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
    bufn_set32(rows, w + 8, if row.excluded then 1 else 0)
end

fun search{c,n,low,high:nat | 36 * n <= c; c <= SZ_MAX; low <= high; high <= n} .<high-low>. (
    rows: !BufN(c),
    n: int(n),
    cp: int,
    low: int(low),
    high: int(high)
): [k:int | k >= ~1; k < n] int(k) =
    if low >= high then
        ~1
    else let
        val mid = low + half(high - low)
        val value = bufn_get32(rows, 9 * mid)
    in
        if ilt(cp, value) then
            search(rows, n, cp, low, mid)
        else if igt(cp, value) then
            search(rows, n, cp, mid + 1, high)
        else
            mid
    end

implement normalization_row_search(rows, n, cp) = search(rows, n, cp, 0, n)
