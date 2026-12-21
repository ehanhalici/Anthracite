staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"

(* The header of a mark subtable that lies in the first m bytes of the image (m is the length the
   caller bound it to): every span of the result lies in them. *)
fun gpos_mark_header{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX}(
    b: !BufN(n),
    image: int(m),
    span: OtSpanAt(o, l),
    glyphs: OtGlyphCount
):<1> GposMarkHeaderRead(m)
(* The anchor of every mark record: one row per record, each read through its record's offset. *)
fun gpos_mark_anchors{n,m,a:nat | m <= n; a <= 65535}(
    b: !BufN(n),
    array: GposMarkArrayOf(m, a),
    count: int(a)
):<1> OtAnchorCacheRead
(* The rows of a target array or of a ligature attach table: g targets (or components) of c classes
   each, one Offset16 per class, after the count word. The product is taken exactly in 64 bits and
   is the row count when its rows end inside the l bytes (ot_rows_fit's test, with header 2 and stride
   2 * c); otherwise ~1. *)
fun gpos_mark_rows{g,c,l:nat | g <= 65535; 1 <= c; c <= 65535; l <= SZ_MAX}(
    g: int(g),
    c: int(c),
    l: int(l)
):<> [p:int | p == ~1 || (0 <= p && 2 + 2 * p <= l)] int(p)
(* The anchors of a target array of count rows after its count word: the rows end at the floor
   2 + 2 * count, which is tested against the array here. *)
fun gpos_attachment_anchors{n,m,g:nat | m <= n}{p:nat | 2 + 2 * p <= SZ_MAX}(
    b: !BufN(n),
    array: GposTargetArrayOf(m, g),
    count: int(p)
):<1> OtAnchorCacheRead
