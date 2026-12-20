staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "font/opentype/item_variation/ot_item_variation_types.sats"

(* The deltas below are signed sums of 16-bit table deltas weighted by region scalars, rounded: an I32 whose
   range follows the font file (a sum of up to 65535 columns of 16-bit deltas, each weighted by a 16.16
   scalar in 0..65536, rounds inside 32 bits); the scalar is a 16.16 weight in 0..65536. *)

(* The same over the indexed image: a span proven inside it is parsed with every read proven; a
   stored descriptor (regions, store, data span) is bound to the image once per query. *)
fun ot_item_var_store_parse_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l)
):<1> OtItemVarStoreRead

fun ot_item_var_region_scalar_n{n,k:nat}(
    b: !BufN(n),
    regions: OtVariationRegionList,
    regionIndex: Int,
    coords: !BufN(k),
    axisCount: Int
):<1> [s:nat | s <= 65536] int(s)

fun ot_item_var_store_delta_n{n,k:nat}(
    b: !BufN(n),
    store: OtItemVarStoreInfo,
    outerIndex: Int,
    innerIndex: Int,
    coords: !BufN(k),
    axisCount: Int
):<1> I32

fun ot_item_var_data_delta_n{n,o,l,k:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    regions: OtVariationRegionList,
    inner: Int,
    coords: !BufN(k),
    axisCount: Int
):<1> I32
