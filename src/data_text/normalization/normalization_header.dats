#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
#include "data_text/normalization/normalization_word.hats"

#define NORMALIZATION_HEADER_BYTES 32

(* The header word i of a buffer whose logical length n holds the 8 header words. *)
fn header_word{c,n:nat | n <= c; n <= SZ_MAX; 32 <= n}{i:nat | i < 8}(
    b: !BufN(c),
    n: int(n),
    i: int(i)
): I32 = norm_raw_word(b, i)

(* A buffer shorter than the header reads as an all-zero (so invalid) header. *)
implement normalization_header_read(bytes) = let
    val n = bufn_len(bytes)
in
    if n >= NORMALIZATION_HEADER_BYTES then
        @{
            rows = header_word(bytes, n, 2),
            mappings = header_word(bytes, n, 3),
            pairs = header_word(bytes, n, 4),
            expansion = header_word(bytes, n, 5),
            depth = header_word(bytes, n, 6)
        }
    else
        @{rows = 0, mappings = 0, pairs = 0, expansion = 0, depth = 0}
end

(* The pair words after the rows and mappings: a whole number of pairs, as many as the header says. *)
fn pairs_valid{a,mp:nat}(after_rows: int(a), mappings: int(mp), pairs: I32): bool =
    if mappings > after_rows then
        false
    else let
        val pair_words = after_rows - mappings
    in
        pair_words % 3 = 0 andalso pairs = pair_words / 3
    end

(* The header must account for every word: rows, then mappings, then pairs. *)
fn sizes_valid{n:nat | n <= SZ_MAX}(size: int(n), h: NormalizationHeader): bool = let
    val words = size / 4
    val rows = h.rows
    val mappings = h.mappings
in
    if words < NORMALIZATION_HEADER_WORDS then
        false
    else if rows <= 0 then
        false
    else if mappings < 0 then
        false
    else if h.pairs < 0 then
        false
    else let
        val payload = words - NORMALIZATION_HEADER_WORDS
    in
        if rows > payload / NORMALIZATION_ROW_WORDS then
            false
        else
            pairs_valid(payload - NORMALIZATION_ROW_WORDS * rows, mappings, h.pairs)
    end
end

(* 1 <= depth <= rows + 1 and 3 <= expansion <= NORMALIZATION_WORK_LIMIT / (depth + 1). A depth
   at or past the work limit leaves no expansion (the quotient is 0), so it is refused first. *)
fn limits_valid(h: NormalizationHeader): bool = let
    val depth = h.depth
in
    if depth < 1 then
        false
    else if depth - 1 > h.rows then
        false
    else if depth >= NORMALIZATION_WORK_LIMIT then
        false
    else
        h.expansion >= 3 andalso h.expansion <= NORMALIZATION_WORK_LIMIT / (depth + 1)
end

fn fields_valid{c,n:nat | n <= c; n <= SZ_MAX; 32 <= n}(
    b: !BufN(c),
    n: int(n),
    h: NormalizationHeader
): bool =
    n % 4 = 0
        andalso header_word(b, n, 0) = NORMALIZATION_MAGIC
        andalso header_word(b, n, 1) = NORMALIZATION_VERSION
        andalso header_word(b, n, 7) = 0
        andalso sizes_valid(n, h)
        andalso limits_valid(h)

implement normalization_header_valid(bytes, h) = let
    val n = bufn_len(bytes)
in
    if n >= NORMALIZATION_HEADER_BYTES then
        fields_valid(bytes, n, h)
    else
        false
end
