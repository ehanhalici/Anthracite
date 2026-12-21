#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"

#define NORMALIZATION_HEADER_BYTES 32

(* 1 <= depth <= rows + 1 and 3 <= expansion <= NORMALIZATION_WORK_LIMIT / (depth + 1). A depth
   at or past the work limit leaves no expansion (the quotient is 0), so it is refused first. *)
fn limited{n,r,m,p:nat | 0 < r; 4 * norm_body(r,m,p) == n}{e,d:int}(
    rows: int(r),
    mappings: int(m),
    pairs: int(p),
    expansion: int(e),
    depth: int(d)
):<1> NormalizationHeaderRead(n) =
    if depth < 1 then
        NormalizationHeaderInvalid()
    else if depth - 1 > rows then
        NormalizationHeaderInvalid()
    else if depth >= NORMALIZATION_WORK_LIMIT then
        NormalizationHeaderInvalid()
    else if expansion < 3 then
        NormalizationHeaderInvalid()
    else if expansion > NORMALIZATION_WORK_LIMIT then
        NormalizationHeaderInvalid()
    else if expansion > NORMALIZATION_WORK_LIMIT / (depth + 1) then
        NormalizationHeaderInvalid()
    else
        NormalizationHeaderValid(rows, mappings, pairs, expansion, depth)

(* The header must account for every one of the n / 4 words: rows, then mappings, then pairs. *)
fn tiled{n:nat | 32 <= n; n <= SZ_MAX}{r,m,p,e,d:int}(
    length: int(n),
    rows: int(r),
    mappings: int(m),
    pairs: int(p),
    expansion: int(e),
    depth: int(d)
):<1> NormalizationHeaderRead(n) = let
    val words = length / 4
    val payload = words - NORMALIZATION_HEADER_WORDS
in
    if 4 * words != length then
        NormalizationHeaderInvalid()
    else if rows <= 0 then
        NormalizationHeaderInvalid()
    else if mappings < 0 then
        NormalizationHeaderInvalid()
    else if pairs < 0 then
        NormalizationHeaderInvalid()
    else if rows > payload / NORMALIZATION_ROW_WORDS then
        NormalizationHeaderInvalid()
    else let
        val rest = payload - NORMALIZATION_ROW_WORDS * rows
    in
        if mappings > rest then
            NormalizationHeaderInvalid()
        else if pairs > rest then
            NormalizationHeaderInvalid()
        else if 3 * pairs != rest - mappings then
            NormalizationHeaderInvalid()
        else
            limited(rows, mappings, pairs, expansion, depth)
    end
end

implement normalization_header_read(bytes, length) =
    if length < NORMALIZATION_HEADER_BYTES then
        NormalizationHeaderInvalid()
    else if bufn_get32(bytes, 0) != NORMALIZATION_MAGIC then
        NormalizationHeaderInvalid()
    else if bufn_get32(bytes, 1) != NORMALIZATION_VERSION then
        NormalizationHeaderInvalid()
    else if bufn_get32(bytes, 7) != 0 then
        NormalizationHeaderInvalid()
    else
        tiled(
            length,
            bufn_get32(bytes, 2),
            bufn_get32(bytes, 3),
            bufn_get32(bytes, 4),
            bufn_get32(bytes, 5),
            bufn_get32(bytes, 6)
        )
