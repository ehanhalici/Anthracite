#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_row.sats"

#include "data_text/normalization/normalization_table_words.hats"

fn raw_kind_valid{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{i:nat | i < r}(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    i: int(i)
):<> bool = let
    val code = row_field(a, r, m, p, i, 2)
    val excluded = row_field(a, r, m, p, i, 8)
in
    code >= 0 andalso code <= 2 andalso excluded >= 0 andalso excluded <= 1
end

(* The row's mapping span starts at offset (the end of the previous one; rows checks that it fits
   the mapping table), and its lengths and depth are inside the header's bounds. *)
fn row_counts_valid(row: NormalizationRow, h: NormalizationHeader, offset: int): bool =
    row.offset = offset
        andalso row.canonical > 0
        andalso row.canonical <= row.compatibility
        andalso row.compatibility <= h.expansion
        andalso row.depth >= 0
        andalso row.depth <= h.depth

fn row_valid{o:nat}(
    row: NormalizationRow,
    h: NormalizationHeader,
    previous: int,
    offset: int(o)
): bool = let
    val leaf =
        row.count = 0
            andalso row.depth = 0
            andalso row.canonical = 1
            andalso row.compatibility = 1
            andalso row.ccc > 0
in
    normalization_scalar_valid(row.cp)
        andalso row.cp > previous
        andalso row.ccc >= 0
        andalso row.ccc <= 255
        andalso not(normalization_hangul_syllable(row.cp))
        andalso row_counts_valid(row, h, offset)
        andalso (
            if normalization_has_mapping(row.kind) then
                row.count > 0 andalso row.depth > 0
            else
                leaf
        )
end

(* Rows ascend by scalar and their mapping spans tile [0, mappings): row i's span starts at
   offset (the end of the previous one). true when every row is valid and the last span ends at
   the header's mapping count. *)
fun rows
    {l:addr}
    {w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}
    {i:nat | i <= r}
    {o:nat | o <= m}
    .<r-i>.
(
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    h: NormalizationHeader,
    i: int(i),
    previous: int,
    offset: int(o)
): bool =
    if i >= r then
        offset = h.mappings
    else if not(raw_kind_valid(a, r, m, p, i)) then
        false
    else let
        val row = row_read(a, r, m, p, i)
        val count = row_field(a, r, m, p, i, 4)
    in
        if not(row_valid(row, h, previous, offset)) then
            false
        else if count < 0 then
            false
        else if count > m - offset then
            false
        else
            rows(a, r, m, p, h, i + 1, row.cp, offset + count)
    end

fun mappings{l:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX}{k:nat | k <= m} .<m-k>. (
    a: !NormWords(l, w),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k)
): bool =
    if k >= m then
        true
    else
        normalization_scalar_valid(mapping_word(a, r, m, p, k)) andalso mappings(a, r, m, p, k + 1)

implement normalization_structure_valid(data) = let
    val+ NormalizationData(a, _, h, r, m, p, _) = data
in
    rows(a, r, m, p, h, 0, ~1, 0) andalso mappings(a, r, m, p, 0)
end
