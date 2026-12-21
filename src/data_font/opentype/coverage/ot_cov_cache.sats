staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

fun ot_cov_cache_make{m:nat}{n:nat | n <= SZ_MAX}(count: int(n)):<1> OtCoverageCache(m, n, 0)
fun ot_cov_cache_count{m,n,i:nat}(cache: !OtCoverageCache(m, n, i)):<> int(n)
fun ot_cov_cache_filled{m,n,i:nat}(cache: !OtCoverageCache(m, n, i)):<> int(i)
fun ot_cov_cache_append{m,n,i:nat | i < n}(
    cache: OtCoverageCache(m, n, i),
    info: OtCoverageBound(m)
):<!wrt> OtCoverageCache(m, n, i + 1)
fun ot_cov_cache_get{m,n,i:nat | i < n}(
    cache: !OtCoverageCache(m, n, n),
    index: int(i)
):<> OtCoverageBound(m)
fun ot_cov_cache_dispose{m,n,i:nat}(cache: OtCoverageCache(m, n, i)):<1> void
(* Fields is a borrowed uint32 list of checked-source Offset16 field locations,
   not cloned Coverage bytes. Referenced tables are parsed exactly once and bound to the image (m = n). *)
fun ot_cov_cache_read_n{n:nat}(
    b: !BufN(n),
    span: OtSpan,
    fields: &Buf >> _,
    floor: Nat,
    glyphs: OtGlyphCount
):<1> OtCoverageCacheReadOf(n)
fun ot_cov_cache_read(
    b: !Buf,
    span: OtSpan,
    fields: &Buf >> _,
    floor: Nat,
    glyphs: OtGlyphCount
):<1> OtCoverageCacheRead
