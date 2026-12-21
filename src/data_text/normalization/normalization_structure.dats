#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_row.sats"

(* The row's mapping span starts at offset (the end of the previous one; rows checks that it fits
   the mapping table), and its lengths and depth are inside the header's bounds. *)
fn row_counts_valid(
    row: NormalizationRow,
    expansion: NormExpansion,
    depth: NormDepth,
    offset: Sz
):<> bool =
    row.offset = offset
        andalso row.canonical > 0
        andalso row.canonical <= row.compatibility
        andalso row.compatibility <= expansion
        andalso row.depth >= 0
        andalso row.depth <= depth

fn row_valid(
    row: NormalizationRow,
    expansion: NormExpansion,
    depth: NormDepth,
    previous: UnicodeScalarRead,
    offset: Sz
):<> bool = let
    val leaf =
        row.count = 0
            andalso row.depth = 0
            andalso row.canonical = 1
            andalso row.compatibility = 1
            andalso row.ccc > 0
in
    normalization_scalar_valid(row.cp)
        andalso row.cp > previous
        andalso not(normalization_hangul_syllable(row.cp))
        andalso row_counts_valid(row, expansion, depth, offset)
        andalso (
            if normalization_has_mapping(row.kind) then
                row.count > 0 andalso row.depth > 0
            else
                leaf
        )
end

(* The row with its span at offset, inside the m mapping words. *)
fn row_placed{m:nat}{o,c:nat | o + c <= m}(
    row: NormalizationRow,
    offset: int(o),
    count: int(c)
):<> NormalizationRowOf(m) =
    @{
        cp = row.cp,
        ccc = row.ccc,
        kind = row.kind,
        offset = offset,
        count = count,
        depth = row.depth,
        canonical = row.canonical,
        compatibility = row.compatibility,
        excluded = row.excluded
    }

(* Rows ascend by scalar and their mapping spans tile [0, m): row i's span starts at offset (the end
   of the previous one). true when every row is valid and the last span ends at m. Each row's words
   are parsed once by the row gate and the row is stored at i. *)
fun rows
    {c,r,m,p:nat | 4 * norm_body(r,m,p) <= c; c <= SZ_MAX}
    {lr:addr}
    {i:nat | i <= r}
    {o:nat | o <= m}
    .<r-i>.
(
    bytes: !BufN(c),
    decoded: !arrayptr(NormalizationRowOf(m), lr, r),
    r: int(r),
    m: int(m),
    p: int(p),
    expansion: NormExpansion,
    depth: NormDepth,
    i: int(i),
    previous: UnicodeScalarRead,
    offset: int(o)
):<!wrt> bool =
    if i >= r then
        offset = m
    else let
        val parsed = normalization_row_read(bytes, 8 + 9 * i)
        val row = parsed.1
        val count = row.count
    in
        if not(parsed.0) then
            false
        else if not(row_valid(row, expansion, depth, previous, offset)) then
            false
        else if count > m - offset then
            false
        else let
            val placed = row_placed{m}(row, offset, count)
            val () = arrayptr_set_at<NormalizationRowOf(m)>(decoded, g1int2uint_int_size(i), placed)
        in
            rows(bytes, decoded, r, m, p, expansion, depth, i + 1, row.cp, offset + count)
        end
    end

fun mappings
    {c,r,m,p:nat | 4 * norm_body(r,m,p) <= c; c <= SZ_MAX}
    {lm:addr}
    {k:nat | k <= m}
    .<m-k>.
(
    bytes: !BufN(c),
    decoded: !arrayptr(UnicodeScalar, lm, m),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k)
):<!wrt> bool =
    if k >= m then
        true
    else let
        val cp = normalization_scalar_word(bytes, 8 + 9 * r + k)
    in
        if cp < 0 then
            false
        else let
            val () = arrayptr_set_at<UnicodeScalar>(decoded, g1int2uint_int_size(k), cp)
        in
            mappings(bytes, decoded, r, m, p, k + 1)
        end
    end

implement normalization_structure_read(bytes, r, m, p, expansion, depth, decoded, words) =
    if rows(bytes, decoded, r, m, p, expansion, depth, 0, ~1, 0) then
        mappings(bytes, words, r, m, p, 0)
    else
        false
