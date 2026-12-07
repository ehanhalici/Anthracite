#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_text/unicode/unicode_sort.sats"
staload "data_font/opentype/layout/ot_layout_tags.sats"
staload "data_font/opentype/layout/ot_layout_feature_set.sats"

(* Big-endian tag word i of a table of c >= 4*(i+1) bytes; a first byte above 127
   cannot be a tag and reads as -1, like sfnt_be32. *)
fun tag_word{c,i:nat | c <= SZ_MAX; 4 * i + 4 <= c}(b: !BufN(c), i: int(i)): OtTagCode = let
    val hi = bufn_get(b, 4 * i) * 256 + bufn_get(b, 4 * i + 1)
in
    if hi > 32767 then
        ~1
    else
        hi * WORD16_MODULUS + (bufn_get(b, 4 * i + 2) * 256 + bufn_get(b, 4 * i + 3))
end

(* Tag i < count holds from the invariant i + n = count. *)
fun convert{c,count,i,n:nat | i + n == count; count <= 65535; 4 * count <= c; c <= SZ_MAX} .<n>. (
    n: int(n),
    b: !BufN(c),
    count: int(count),
    index: int(i)
): bool =
    if n = 0 then
        true
    else let
        val code = tag_word(b, index)
    in
        if not(ot_tag_valid(code)) then
            false
        else let
            val () = bufn_set32(b, index, code)
        in
            convert(n - 1, b, count, index + 1)
        end
    end

fun reject(b: Buf, reason: OtErrorReason): OtFeatureSetRead = let
    val () = buf_free(b)
in
    FeatureSetRejected(reason)
end

(* The tags are ordered in place; a table the sort cannot order (a negative tag word) is rejected. *)
fun sorted{c,n:nat | 4 * n <= c; n <= 65535}(b: BufN(c), count: int(n)): OtFeatureSetRead =
    if word_rows_sort(b, count, 1, 0) then
        FeatureSetAccepted(OtFeatureSet(b, count))
    else let
        val () = bufn_free(b)
    in
        FeatureSetRejected(OtFormat())
    end

(* The words are the table's bytes four at a time: its length is a multiple of four and holds
   at most 65535 of them. *)
fun checked{c,n:nat | 4 * n <= c; n <= 65535; c <= SZ_MAX}(
    table: BufN(c),
    count: int(n)
): OtFeatureSetRead =
    if convert(count, table, count, 0) then
        sorted(table, count)
    else
        reject(buf_index_close(table), OtFormat())

implement ot_feature_set_parse(b) = let
    val [c:int] table = buf_index_open(b)
    val size = bufn_len(table)
in
    if size > 262140 then
        reject(buf_index_close(table), OtBounds())
    else if size % 4 != 0 then
        reject(buf_index_close(table), OtBounds())
    else
        checked(table, size / 4)
end

(* Binary search over words [lo, hi) of n sorted tags; the range shrinks every step. *)
fun find{c,n,lo,hi:nat | 4 * n <= c; n <= 65535; lo <= hi; hi <= n} .<hi-lo>. (
    b: !BufN(c),
    n: int(n),
    code: int,
    lo: int(lo),
    hi: int(hi)
): bool =
    if lo >= hi then
        false
    else let
        val mid = ot_midpoint_at(lo, hi)
        val value = bufn_get32(b, mid)
    in
        if code < value then
            find(b, n, code, lo, mid)
        else if code > value then
            find(b, n, code, mid + 1, hi)
        else
            true
    end

implement ot_feature_set_contains(set, tag) = let
    val+ OtFeatureSet(b, n) = set
in
    find(b, n, tag.code, 0, n)
end

implement ot_feature_set_dispose(set) = let
    val+ ~OtFeatureSet(b, n) = set
in
    bufn_free(b)
end
