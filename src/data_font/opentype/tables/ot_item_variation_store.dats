#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/ot_item_variation_types.sats"
staload "data_font/opentype/tables/ot_item_variation.sats"

(* The subtable offsets lie inside the span (8 + 4*count <= length): each is a proven read. *)
fun validate_subtables
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 8 + 4 * c <= l; i <= c}
    .<c-i>.
(b: !BufN(n), span: OtSpanAt(o, l), count: int(c), i: int(i)):<1> bool =
    if i >= count then
        true
    else let
        val off = ot_u32_at(b, span, 8 + 4 * i)
        val child = ot_child_at{n,o,l}(span, off, 8 + 4 * count)
    in
        case+ child.kind of
        | ChildPresent() =>
            if child.span.length >= 6 then
                validate_subtables(b, span, count, i + 1)
            else
                false
        | ChildMissing() => false
        | ChildInvalid() => false
    end

(* The bytes a list of regions of axisCount axes needs: 4 + regionCount * axisCount * 6, in 64-bit
   arithmetic (two 16-bit counts can pass 32 bits). *)
fn regions_needed{a,r:nat | a <= 65535; r <= 65535}(
    axisCount: int(a),
    regionCount: int(r)
):<> llint = let
    prval pf = mul_make{r,6 * a}()
    prval () = arith_mul_nat_bound{65535,393210}(pf)
in
    llint_add(
        g1int2int_int_llint(4),
        llint_mul(g1int2int_int_llint(regionCount), g1int2int_int_llint(6 * axisCount))
    )
end

fn check_region_bounds{n,o,l,c:nat | o + l <= n; o + l <= SZ_MAX; 8 + 4 * c <= l; c <= 65535}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    rspan: OtSpan,
    axisCount: natLte(65535),
    regionCount: natLte(65535),
    count: int(c)
):<1> OtItemVarStoreRead =
    if g0int2int_int_llint(rspan.length) < regions_needed(axisCount, regionCount) then
        ItemVarStoreRejected(ot_error(OtBounds(), span))
    else if not(validate_subtables(b, span, count, 0)) then
        ItemVarStoreRejected(ot_error(OtBounds(), span))
    else let
        val rlist: OtVariationRegionList = @{
            span = rspan,
            axisCount = axisCount,
            regionCount = regionCount
        }
        val info: OtItemVarStoreInfo = @{span = span, regions = rlist, dataCount = count}
    in
        ItemVarStoreAccepted(info)
    end

fn parse_store_regions{n,o,l,c:nat | o + l <= n; o + l <= SZ_MAX; 8 + 4 * c <= l; c <= 65535}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    rlistChild: OtChildSzOf(n),
    count: int(c)
):<1> OtItemVarStoreRead =
    case+ rlistChild.kind of
    | ChildPresent() => let
            val rspan = rlistChild.span
        in
            if rspan.length < 4 then
                ItemVarStoreRejected(ot_error(OtBounds(), span))
            else let
                val axisCount = ot_u16_at(b, rspan, 0)
                val regionCount = ot_u16_at(b, rspan, 2)
            in
                check_region_bounds(b, span, rspan, axisCount, regionCount, count)
            end
        end
    | ChildMissing() => ItemVarStoreRejected(ot_error(OtBounds(), span))
    | ChildInvalid() => ItemVarStoreRejected(ot_error(OtBounds(), span))

(* A present region list lies at or after the subtable offsets and before the end of the span,
   so a store whose offsets do not fit its span has no valid region list: OtBounds, as before. *)
fn parse_store{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l)
):<1> OtItemVarStoreRead =
    if span.length < 8 then
        ItemVarStoreRejected(ot_error(OtBounds(), span))
    else if ot_u16_at(b, span, 0) != 1 then
        ItemVarStoreRejected(ot_error(OtFormat(), span))
    else let
        val rlistOff = ot_u32_at(b, span, 2)
        val count = ot_u16_at(b, span, 6)
    in
        if 8 + 4 * count > span.length then
            ItemVarStoreRejected(ot_error(OtBounds(), span))
        else let
            val rlist = ot_child_at{n,o,l}(span, rlistOff, 8 + 4 * count)
        in
            parse_store_regions(b, span, rlist, count)
        end
    end

implement ot_item_var_store_parse_n{n,o,l}(b, span) = let
    val cap = bufn_capacity(b)
in
    parse_store(b, span)
end

fn store_missing():<1> I32 = let
    val () = println!("event=item_var_store status=rejected reason=subtable_outside_store")
in
    0
end

(* The data of an outer index: the subtable offset is a proven read of the offsets table, and a
   subtable the offset does not name (absent, or outside the store) adds nothing. *)
fn store_delta_at{n,o,l,k,d,u:nat | o + l <= n; o + l <= SZ_MAX; d <= 65535; u < d}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    store: OtItemVarStoreInfo,
    outer: int(u),
    dataCount: int(d),
    innerIndex: int,
    coords: !BufN(k),
    axisCount: int
):<1> I32 =
    if 8 + 4 * outer + 4 > s.length then
        store_missing()
    else let
        val off = ot_u32_at(b, s, 8 + 4 * outer)
        val child = ot_child_at{n,o,l}(s, off, 8 + 4 * dataCount)
    in
        case+ child.kind of
        | ChildPresent() =>
            ot_item_var_data_delta_n(b, child.span, store.regions, innerIndex, coords, axisCount)
        | ChildMissing() => 0
        | ChildInvalid() => 0
    end

fn store_delta_bound{n,k:nat}(
    b: !BufN(n),
    store: OtItemVarStoreInfo,
    outerIndex: int,
    innerIndex: int,
    coords: !BufN(k),
    axisCount: int
):<1> I32 = let
    val outer = airlock_int(outerIndex)
    val dc = store.dataCount
in
    if outer < 0 then
        0
    else if outer >= dc then
        0
    else let
        val s = ot_span_lift(store.span)
        val m = bufn_len(b)
    in
        if ot_span_in(m, s) then
            store_delta_at(b, s, store, outer, dc, innerIndex, coords, axisCount)
        else
            store_missing()
    end
end

implement ot_item_var_store_delta_n{n,k}(b, store, outerIndex, innerIndex, coords, axisCount) =
    store_delta_bound(b, store, outerIndex, innerIndex, coords, axisCount)
