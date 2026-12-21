staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"

fun gpos_mark_coverage{n,m,o,l,f:nat | m <= n; o + l <= m; m <= SZ_MAX; f + 2 <= l; 12 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    field: int(f),
    glyphs: OtGlyphCount
):<1> OtCoverageRead
fun gpos_mark_arrays{n,m,o,l,a,g:nat | m <= n; o + l <= m; m <= SZ_MAX; 12 <= l}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    marks: OtCoverageInfoOf(a),
    targets: OtCoverageInfoOf(g),
    classes: GposClasses,
    glyphs: OtGlyphCount
):<1> GposMarkHeaderRead(m)
(* Every mark record names a class below the class count: the rows are the array's own. *)
fun gpos_mark_records{n,o,l,c:nat | o + l <= n; o + l <= SZ_MAX; 2 + 4 * c <= l; c <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    classes: natLte(65535)
):<1> bool
(* The Offset16 field locations of the k mark records' anchors. *)
fun gpos_mark_record_fields{k:nat | k <= 65535}(count: int(k)):<1> Buf
(* The same for the k attachment rows of a target array (k a count the font fixes by a product, its
   rows inside an image). *)
fun gpos_attachment_fields{k:nat | 2 + 2 * k <= SZ_MAX}(count: int(k)):<1> Buf
