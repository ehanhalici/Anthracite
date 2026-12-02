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
    glyphs: int
): GposMarkHeaderRead(m)
(* The anchor of every mark record: one row per record, each read through its record's offset. *)
fun gpos_mark_anchors{n,m,a:nat | m <= n; a <= 65535}(
    b: !BufN(n),
    array: GposMarkArrayOf(m, a),
    count: int(a)
): OtAnchorCacheRead
(* The anchors of a target array whose rows the font fixes by a product (count) and whose floor is
   the end of those rows: both are numbers of the font, tested against the array here. *)
fun gpos_attachment_anchors{n,m,g:nat | m <= n}(
    b: !BufN(n),
    array: GposTargetArrayOf(m, g),
    count: int,
    floor: int
): OtAnchorCacheRead
