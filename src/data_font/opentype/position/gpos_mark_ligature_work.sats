staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"

(* A group and the running anchor total after it. *)
typedef GposLigatureRow = @{
    group = GposLigatureGroup,
    next = int
}

(* The group of a ligature attach table: its component rows end at the floor after the component
   count word and the offsets of every component's anchors, and its anchors take components*classes
   rows of the cache after the total so far. Products of two uint16 and a running total: the type
   cannot bound them, so they are the plain arithmetic of the parse. *)
fun gpos_ligature_group_row{c:nat | c <= 65535}(
    span: OtSpan,
    components: int(c),
    classes: GposClasses,
    total: int
): GposLigatureRow
fun gpos_ligature_group_anchors{bn,n,i:nat | i <= n}(
    b: !BufN(bn),
    group: GposLigatureGroup,
    classes: GposClasses,
    cache: OtAnchorCache(n, i)
): GposLigatureAnchorPartial(n)
fun gpos_ligature_anchors{bn,m,a,g,t:nat | m <= bn}(
    b: !BufN(bn),
    info: GposMarkInfoOf(m, a, g),
    marks: OtAnchorCache(a, a),
    groups: GposLigatureGroups(g, g),
    count: int(t)
): GposMarkLigatureBoundRead(m)
