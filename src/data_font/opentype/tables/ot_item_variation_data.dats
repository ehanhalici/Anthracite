#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "foundation/int_kinds.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/ot_item_variation_types.sats"
staload "data_font/opentype/tables/ot_item_variation.sats"

fun round_fixed16(acc: llint): int = let
    val rounded =
        if acc >= 0LL then
            (acc + 32768LL) / 65536LL
        else
            (acc - 32768LL) / 65536LL
in
    airlock_i32(rounded)
end

(* The columns of a row lie inside the span: k < words reads the 16-bit column at rowAt + 2k, a
   later one the byte at rowAt + words + k, and both end before rowAt + words + count. *)
fun column_delta{n,o,l,w,c,a,k:nat | o + l <= n; a + w + c <= l; k < c}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    rowAt: int(a),
    words: int(w),
    count: int(c),
    k: int(k)
): int =
    if k < words then
        ot_s16n(b, s, rowAt + 2 * k)
    else let
        val raw = bufn_get(b, s.offset + rowAt + words + k)
    in
        if raw >= 128 then raw - 256 else raw
    end

fun sum_delta_columns
    {n,o,l,w,c,a,k,z:nat | o + l <= n; 6 + 2 * c <= l; a + w + c <= l; k <= c}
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
        val rindex = ot_u16n(b, s, 6 + 2 * k)
        val sc = ot_item_var_region_scalar_n(b, regions, rindex, coords, axisCount)
        val term = g0int2int_int_llint(delta) * g0int2int_int_llint(sc)
    in
        sum_delta_columns(b, s, regions, words, count, coords, axisCount, rowAt, k + 1, acc + term)
    end

fun row_missing(): int = let
    val () = println!("event=item_var_delta status=rejected reason=row_outside_data")
in
    0
end

(* The 15 low bits of the field count the 16-bit columns. *)
fun words_of{r:nat | r <= 65535}(raw: int(r)): [w:nat | w <= 32767] int(w) =
    if raw >= 32768 then raw - 32768 else raw

fun rows{n,o,l,c,w,z:nat | o + l <= n; 6 + 2 * c <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    regions: OtVariationRegionList,
    inner: int,
    coords: !BufN(z),
    axisCount: int,
    count: int(c),
    words: int(w)
): FontUnitDelta = let
    val rowAtL =
        6LL
            + 2LL * g0int2int_int_llint(count)
            + g0int2int_int_llint(inner) * g0int2int_int_llint(words + count)
in
    if rowAtL + g0int2int_int_llint(words + count) > g0int2int_int_llint(s.length) then
        row_missing()
    else let
        val rowAt = airlock_int(airlock_i32(rowAtL))
    in
        if rowAt < 6 + 2 * count then
            row_missing()
        else if rowAt + words + count > s.length then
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
    end
end

implement ot_item_var_data_delta_n{n,o,l,z}(b, s, regions, inner, coords, axisCount) =
    if s.length < 6 then
        row_missing()
    else let
        val itemCount = ot_u16n(b, s, 0)
        val words = words_of(ot_u16n(b, s, 2))
        val rcount = ot_u16n(b, s, 4)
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
