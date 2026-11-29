#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_row.sats"
#include "foundation/nat_ix.hats"

#include "data_text/normalization/normalization_table_words.hats"

fun raw_kind_valid{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c}{i:nat | i < r}(
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i)
): bool = let
    val code = row_field(b, r, m, p, i, 2)
    val excluded = row_field(b, r, m, p, i, 8)
in
    ige(code, 0) andalso ile(code, 2) andalso ige(excluded, 0) andalso ile(excluded, 1)
end

fun row_valid(row: NormalizationRow, h: NormalizationHeader, previous: int, offset: int): bool = let
    val mapping = normalization_has_mapping(row.kind)
    val leaf =
        ieq(row.count, 0)
            andalso ieq(row.depth, 0)
            andalso ieq(row.canonical, 1)
            andalso ieq(row.compatibility, 1)
            andalso igt(row.ccc, 0)
in
    normalization_scalar_valid(row.cp)
        andalso igt(row.cp, previous)
        andalso ige(row.ccc, 0)
        andalso ile(row.ccc, 255)
        andalso not(normalization_hangul_syllable(row.cp))
        andalso ieq(row.offset, offset)
        andalso ige(row.count, 0)
        andalso ile(row.count, isub(h.mappings, offset))
        andalso igt(row.canonical, 0)
        andalso ile(row.canonical, row.compatibility)
        andalso ile(row.compatibility, h.expansion)
        andalso ige(row.depth, 0)
        andalso ile(row.depth, h.depth)
        andalso (
            if mapping then
                igt(row.count, 0) andalso igt(row.depth, 0)
            else
                leaf
        )
end

(* Rows ascend by scalar and their mapping spans tile [0, mappings); the
   result is the end of the last span (~1 on the first bad row). *)
fun rows{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c}{i:nat | i <= r} .<r-i>. (
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    h: NormalizationHeader,
    i: int(i),
    previous: int,
    offset: int
): int =
    if i >= r then
        offset
    else if not(raw_kind_valid(b, r, m, p, i)) then
        ~1
    else let
        val row = row_read(b, r, m, p, i)
    in
        if not(row_valid(row, h, previous, offset)) then
            ~1
        else
            rows(b, r, m, p, h, i + 1, row.cp, iadd(row.offset, row.count))
    end

fun mappings{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c}{k:nat | k <= m} .<m-k>. (
    b: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k)
): bool =
    if k >= m then
        true
    else
        normalization_scalar_valid(mapping_word(b, r, m, p, k)) andalso mappings(b, r, m, p, k + 1)

fun sized{c,r,m,p:nat}(b: !BufN(c), h: NormalizationHeader, r: int(r), m: int(m), p: int(p)): bool =
    if bufn_capacity(b) >= 4 * (8 + 9 * r + m + 3 * p) then
        ieq(rows(b, r, m, p, h, 0, ~1, 0), h.mappings) andalso mappings(b, r, m, p, 0)
    else
        false

(* A negative header count is not a table: invalid, never clamped to 0. *)
implement normalization_structure_valid(bytes, h) =
    case+ nat_ix(h.rows) of
    | ~None_vt() => false
    | ~Some_vt(r) => (
            case+ nat_ix(h.mappings) of
            | ~None_vt() => false
            | ~Some_vt(m) => (
                    case+ nat_ix(h.pairs) of
                    | ~None_vt() => false
                    | ~Some_vt(p) => sized(bytes, h, r, m, p)
                )
        )
