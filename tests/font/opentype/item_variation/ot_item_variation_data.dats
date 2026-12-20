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
#include "foundation/quotient.hats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "font/opentype/item_variation/ot_item_variation_types.sats"
staload "font/opentype/item_variation/ot_item_variation.sats"

fn row_missing():<1> I32 = let
    val () = println!("event=item_var_delta status=rejected reason=row_outside_data")
in
    0
end

(* A sum of at most 65535 columns, each a 16-bit delta weighted by a scalar of 0..65536 (at most 2^31
   units each), divided by 65536 and rounded away from zero: the quotient of at most
   65535 * 2^31 + 32768 by 65536 is below 2^31 (quotient_lt), so it narrows to an int with no test. *)
stadef COLUMN_MAX = 2147483648
stadef SUM_MAX = 65535 * COLUMN_MAX
stadef ROUNDED_CAP = COLUMN_MAX * 65536

fn round_fixed16{t:int | ~SUM_MAX <= t; t <= SUM_MAX}(acc: llint(t)):<> I32 =
    if acc >= g1int2int_int_llint(0) then let
        val up = llint_add(acc, g1int2int_int_llint(32768))
        prval () = quotient_le{t + 32768,65536}()
        prval () =
            quotient_lt{t + 32768}{65536}{COLUMN_MAX,ROUNDED_CAP}(mul_make{COLUMN_MAX,65536}())
    in
        int_of_llint(llint_ndiv(up, g1int2int_int_llint(65536)))
    end else let
        val down = llint_sub(g1int2int_int_llint(32768), acc)
        prval () = quotient_le{32768 - t,65536}()
        prval () =
            quotient_lt{32768 - t}{65536}{COLUMN_MAX,ROUNDED_CAP}(mul_make{COLUMN_MAX,65536}())
        val q = llint_ndiv(down, g1int2int_int_llint(65536))
    in
        int_of_llint(llint_sub(g1int2int_int_llint(0), q))
    end

(* The row of an item: the product of the item index and the row stride is a 64-bit value of
   two 16-bit quantities, compared with the data's length before it becomes a 32-bit offset. The
   head of the rows and the stride are proven int sums; only the product is 64-bit, at most
   2^31 * 98302 either way. *)
stadef ROW_SPAN = 2147483648 * 98302 + 131076

fn row_start{c,w:nat | c <= 65535; w <= 32767}(
    inner: Int,
    count: int(c),
    words: int(w)
):<> [r:int | ~ROW_SPAN <= r; r <= ROW_SPAN] llint(r) = let
    val [i:int] index = llint_of_any_int(inner)
    val stride = g1int2int_int_llint(words + count)
    prval pf = mul_make{i,w + c}()
    prval () = arith_mul_bound_lemma{2147483648,98302}(pf)
in
    llint_add(g1int2int_int_llint(6 + 2 * count), llint_mul(index, stride))
end

(* The columns of a row lie inside the span: k < words reads the 16-bit column at rowAt + 2k, a
   later one the byte at rowAt + words + k, and both end before rowAt + words + count. *)
fn column_delta{n,o,l,w,c,a,k:nat | o + l <= n; o + l <= SZ_MAX; a + w + c <= l; k < c}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    rowAt: int(a),
    words: int(w),
    count: int(c),
    k: int(k)
):<1> [d:int | ~32768 <= d; d <= 32767] int(d) =
    if k < words then
        ot_s16_at(b, s, rowAt + 2 * k)
    else let
        val raw = bufn_get(b, s.offset + rowAt + words + k)
    in
        if raw >= 128 then raw - 256 else raw
    end

(* The k columns summed so far are at most k * 2^31 units either way: each is a 16-bit delta times
   a scalar of 0..65536. *)
fun sum_delta_columns
    {n,o,l,w,c,a,k,z:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        6 + 2 * c <= l;
        a + w + c <= l;
        k <= c;
        c <= 65535
    }
    {t:int | ~(k * COLUMN_MAX) <= t; t <= k * COLUMN_MAX}
    .<c-k>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    regions: OtVariationRegionList,
    words: int(w),
    count: int(c),
    coords: !BufN(z),
    axisCount: Int,
    rowAt: int(a),
    k: int(k),
    acc: llint(t)
):<1> [r:int | ~SUM_MAX <= r; r <= SUM_MAX] llint(r) =
    if k >= count then
        acc
    else let
        val [d:int] delta = column_delta(b, s, rowAt, words, count, k)
        val rindex = ot_u16_at(b, s, 6 + 2 * k)
        val [x:int] sc = ot_item_var_region_scalar_n(b, regions, rindex, coords, axisCount)
        prval pf = mul_make{d,x}()
        prval () = arith_mul_bound_lemma{32768,65536}(pf)
        val term = llint_mul(g1int2int_int_llint(delta), g1int2int_int_llint(sc))
    in
        sum_delta_columns(
            b,
            s,
            regions,
            words,
            count,
            coords,
            axisCount,
            rowAt,
            k + 1,
            llint_add(acc, term)
        )
    end

(* The 15 low bits of the field count the 16-bit columns. *)
fn words_of{r:nat | r <= 65535}(raw: int(r)):<> [w:nat | w <= 32767] int(w) =
    if raw >= 32768 then raw - 32768 else raw

fun row_sum
    {n,o,l,c,w,z:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l; c <= 65535; w <= 32767}
    {r:int}
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    regions: OtVariationRegionList,
    coords: !BufN(z),
    axisCount: Int,
    count: int(c),
    words: int(w),
    rowAt: int(r)
):<1> I32 =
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
            g1int2int_int_llint(0)
        ))

fn rows{n,o,l,c,w,z:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l; c <= 65535; w <= 32767}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    regions: OtVariationRegionList,
    inner: Int,
    coords: !BufN(z),
    axisCount: Int,
    count: int(c),
    words: int(w)
):<1> I32 = let
    val rowAtL = row_start(inner, count, words)
in
    if llint_add(llint_add(rowAtL, g1int2int_int_llint(words)), g1int2int_int_llint(count))
        > g1int2int_int_llint(s.length)
    then
        row_missing()
    else if rowAtL < g1int2int_int_llint(6 + 2 * count) then
        row_missing()
    else
        (* 6 + 2 * count <= rowAt and rowAt + words + count <= the span's length: the narrowing
           is proven. *)
        row_sum(b, s, regions, coords, axisCount, count, words, int_of_llint(rowAtL))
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
