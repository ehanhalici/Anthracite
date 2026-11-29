#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_text/unicode/unicode_sort.sats"
staload "data_font/opentype/layout/ot_layout_tags.sats"
staload "data_font/opentype/layout/ot_layout_feature_set.sats"

(* Big-endian tag word i of a table of c >= 4*(i+1) bytes; a first byte above 127
   cannot be a tag and reads as -1, like sfnt_be32. *)
fun tag_word{c,i:nat | 4 * i + 4 <= c}(b: !BufN(c), i: int(i)): int = let
    val hi = iadd(imul(bufn_get(b, 4 * i), 256), bufn_get(b, 4 * i + 1))
in
    if igt(hi, 32767) then
        ~1
    else
        iadd(
            imul(hi, WORD16_MODULUS),
            iadd(imul(bufn_get(b, 4 * i + 2), 256), bufn_get(b, 4 * i + 3))
        )
end

(* Tag i < count holds from the invariant i + n = count. *)
fun convert{c,count,i,n:nat | i + n == count; 4 * count <= c} .<n>. (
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
fun sorted{c,n:nat | 4 * n <= c}(b: BufN(c), count: int(n)): OtFeatureSetRead =
    if word_rows_sort(b, count, 1, 0) then
        FeatureSetAccepted(OtFeatureSet(b, count))
    else let
        val () = bufn_free(b)
    in
        FeatureSetRejected(OtFormat())
    end

fun checked{n:nat}(b: Buf, count: int(n), size: int): OtFeatureSetRead = let
    val [c:int] table = buf_index_open(b)
in
    if bufn_capacity(table) >= 4 * count then (
        if convert(count, table, count, 0) then
            sorted(table, count)
        else
            reject(buf_index_close(table), OtFormat())
    ) else
        reject(buf_index_close(table), OtBounds())
end

implement ot_feature_set_parse(b) = let
    val size = buf_len(b)
in
    if ine(imod(size, 4), 0) orelse igt(size, 262140) then
        reject(b, OtBounds())
    else let
        val n = airlock_int(idiv(size, 4))
    in
        if n >= 0 then
            checked(b, n, size)
        else let
            val () = println!("event=ot_feature_set status=rejected reason=negative_size")
        in
            reject(b, OtBounds())
        end
    end
end

(* Binary search over words [lo, hi) of n sorted tags. *)
fun find{c,n,fuel:nat | 4 * n <= c} .<fuel>. (
    fuel: int(fuel),
    b: !BufN(c),
    n: int(n),
    code: int,
    lo: natLte(n),
    hi: natLte(n)
): int =
    if lo >= hi then
        0
    else if fuel = 0 then
        0
    else let
        val mid = airlock_int(lo + half(hi - lo))
    in
        if mid < 0 then
            0
        else if mid >= n then
            0
        else let
            val value = bufn_get32(b, mid)
        in
            if ilt(code, value) then
                find(fuel - 1, b, n, code, lo, mid)
            else if igt(code, value) then
                find(fuel - 1, b, n, code, mid + 1, hi)
            else
                1
        end
    end

implement ot_feature_set_contains(set, tag) = let
    val+ OtFeatureSet(b, n) = set
in
    ieq(find(n + 1, b, n, tag.code, 0, n), 1)
end

implement ot_feature_set_dispose(set) = let
    val+ ~OtFeatureSet(b, n) = set
in
    bufn_free(b)
end
