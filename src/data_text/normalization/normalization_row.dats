#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_row.sats"

implement normalization_kind_of(code) =
    case+ code of
    | 0 => NoMapping()
    | 1 => CanonicalMapping()
    | 2 => CompatibilityMapping()
    | _ => NoMapping() (* table rows are range-checked at load *)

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

implement normalization_row_read(rows, w) =
    @{
        cp = bufn_get32(rows, w),
        ccc = bufn_get32(rows, w + 1),
        kind = normalization_kind_of(bufn_get32(rows, w + 2)),
        offset = bufn_get32(rows, w + 3),
        count = bufn_get32(rows, w + 4),
        depth = bufn_get32(rows, w + 5),
        canonical = bufn_get32(rows, w + 6),
        compatibility = bufn_get32(rows, w + 7),
        excluded = igt(bufn_get32(rows, w + 8), 0)
    }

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
