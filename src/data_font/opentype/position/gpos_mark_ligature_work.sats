staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"

(* A group and the running anchor total after it. *)
typedef GposLigatureRow = @{
    group = GposLigatureGroup,
    next = I32
}

(* The group of a ligature attach table: its anchors take the p = components*classes rows of the
   cache after the total so far (rows proven to end inside the span by gpos_mark_rows). The running
   total is held to the int range (foundation/saturating.hats): the capacity test after each group
   rejects any total past the work budget long before. *)
fun gpos_ligature_group_row{c:nat | c <= 65535}{p:nat | 2 + 2 * p <= SZ_MAX}(
    span: OtSpan,
    components: int(c),
    anchors: int(p),
    total: I32
):<> GposLigatureRow
fun gpos_ligature_group_anchors{bn,n,i:nat | i <= n}(
    b: !BufN(bn),
    group: GposLigatureGroup,
    cache: OtAnchorCache(n, i)
):<1> GposLigatureAnchorPartial(n)
fun gpos_ligature_anchors{bn,m,a,g,t:nat | m <= bn; t <= SZ_MAX}(
    b: !BufN(bn),
    info: GposMarkInfoOf(m, a, g),
    marks: OtAnchorCache(a, a),
    groups: GposLigatureGroups(g, g),
    count: int(t)
):<1> GposMarkLigatureBoundRead(m)
