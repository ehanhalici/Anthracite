#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
(* Every + - * / % and unary ~ on an int below proves that its result fits (arith_strict); the llint
   operations are the prelude's. *)
#include "foundation/arith_strict.hats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/ot_item_variation_types.sats"
staload "data_font/opentype/tables/ot_item_variation.sats"

fun row_missing(): I32 = let
    val () = println!("event=item_var_delta status=rejected reason=row_outside_data")
in
    0
end

(* A sum of at most 65535 columns, each a 16-bit delta weighted by a scalar of 0..65536, divided
   by 65536 and rounded away from zero, has at most 65535 * 32768 + 1 units: inside 32 bits. The
   llint sum carries no static bound (llint has no indexed form here), so it is narrowed with
   airlock_i32 and lifted; the two range tests below are always false at run time and only give
   the solver the I32 bound. *)
fun rounded_away(acc: llint): llint =
    if acc >= 0LL then
        (acc + 32768LL) / 65536LL
    else
        (acc - 32768LL) / 65536LL

fun round_fixed16(acc: llint): I32 = let
    val i = airlock_int(airlock_i32(rounded_away(acc)))
in
    if i > 2147483647 then
        row_missing()
    else if i < ~2147483647 then
        row_missing()
    else
        i
end

(* The row of an item: the product of the item index and the row stride is a 64-bit value of
   two 16-bit quantities, compared with the data's length before it becomes a 32-bit offset. The
   head of the rows and the stride are proven int sums; only the product is 64-bit. *)
fun row_start{c,w:nat | c <= 65535; w <= 32767}(inner: int, count: int(c), words: int(w)): llint =
    g0int2int_int_llint(6 + 2 * count)
        + g0int2int_int_llint(inner) * g0int2int_int_llint(words + count)

(* The columns of a row lie inside the span: k < words reads the 16-bit column at rowAt + 2k, a
   later one the byte at rowAt + words + k, and both end before rowAt + words + count. *)
fun column_delta{n,o,l,w,c,a,k:nat | o + l <= n; o + l <= SZ_MAX; a + w + c <= l; k < c}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    rowAt: int(a),
    words: int(w),
    count: int(c),
    k: int(k)
): [d:int | ~32768 <= d; d <= 32767] int(d) =
    if k < words then
        ot_s16_at(b, s, rowAt + 2 * k)
    else let
        val raw = bufn_get(b, s.offset + rowAt + words + k)
    in
        if raw >= 128 then raw - 256 else raw
    end

fun sum_delta_columns
    {n,o,l,w,c,a,k,z:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l; a + w + c <= l; k <= c}
    .<c-k>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    regions: OtVariationRegionList,
    words: int(w),
    count: int(c),
    coords: !BufN(z),
    axisCount: int,
    rowAt: int(a),
    k: int(k),
    acc: llint
): llint =
    if k >= count then
        acc
    else let
        val delta = column_delta(b, s, rowAt, words, count, k)
        val rindex = ot_u16_at(b, s, 6 + 2 * k)
        val sc = ot_item_var_region_scalar_n(b, regions, rindex, coords, axisCount)
        val term = g0int2int_int_llint(delta) * g0int2int_int_llint(sc)
    in
        sum_delta_columns(b, s, regions, words, count, coords, axisCount, rowAt, k + 1, acc + term)
    end

(* The 15 low bits of the field count the 16-bit columns. *)
fun words_of{r:nat | r <= 65535}(raw: int(r)): [w:nat | w <= 32767] int(w) =
    if raw >= 32768 then raw - 32768 else raw

fun row_sum
    {n,o,l,c,w,z:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l; c <= 65535; w <= 32767}
    {r:int}
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    regions: OtVariationRegionList,
    coords: !BufN(z),
    axisCount: int,
    count: int(c),
    words: int(w),
    rowAt: int(r)
): I32 =
    if rowAt < 6 + 2 * count then
        row_missing()
    else if rowAt > s.length then
        row_missing()
    else if rowAt + (words + count) > s.length then
        row_missing()
    else
        round_fixed16(sum_delta_columns(
            b,
            s,
            regions,
            words,
            count,
            coords,
            axisCount,
            rowAt,
            0,
            0LL
        ))

fun rows{n,o,l,c,w,z:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l; c <= 65535; w <= 32767}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    regions: OtVariationRegionList,
    inner: int,
    coords: !BufN(z),
    axisCount: int,
    count: int(c),
    words: int(w)
): I32 = let
    val rowAtL = row_start(inner, count, words)
in
    if rowAtL + g0int2int_int_llint(words) + g0int2int_int_llint(count)
        > g0int2int_int_llint(s.length)
    then
        row_missing()
    else
        row_sum(b, s, regions, coords, axisCount, count, words, airlock_int(airlock_i32(rowAtL)))
end

implement ot_item_var_data_delta_n{n,o,l,z}(b, s, regions, inner, coords, axisCount) =
    if s.length < 6 then
        row_missing()
    else let
        val itemCount = ot_u16_at(b, s, 0)
        val words = words_of(ot_u16_at(b, s, 2))
        val rcount = ot_u16_at(b, s, 4)
    in
        if inner < 0 then
            0
        else if inner >= itemCount then
            0
        else if 6 + 2 * rcount > s.length then
            row_missing()
        else
            rows(b, s, regions, inner, coords, axisCount, rcount, words)
    end
