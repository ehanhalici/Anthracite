staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/private/ot_filled_table.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"

(* The rows of the anchor cache the groups so far take. *)
typedef AnchorTotal = [t:nat | t <= OT_ANCHOR_SLOTS_MAX] int(t)

(* The ligature attach table of one target: its components, the first row of its anchors in the
   cache (the running total before it) and its anchor count p = components * classes, whose rows end
   inside its span at 2 + 2 * p. *)
typedef GposLigatureGroup = [p:nat | 2 + 2 * p <= SZ_MAX] @{
    span = OtSpan,
    components = natLte(65535),
    start = AnchorTotal,
    anchors = int(p)
}

vtypedef GposLigatureGroups(n:int,i:int) = OtFilledTable(GposLigatureGroup, n, i)

(* The groups and their anchor total: a sum of natural counts that the capacity test accepted
   after every group, so a natural by the type. *)
datavtype GposLigatureGroupsRead(n:int) =
    | LigatureGroupsAccepted(n) of (GposLigatureGroups(n, n), AnchorTotal)
    | LigatureGroupsRejected(n) of OtError

datavtype GposLigatureAnchorPartial(n:int) =
    | {i:nat | i <= n} LigatureAnchorsPartial(n) of OtAnchorCache(n, i)
    | LigatureAnchorsRejected(n) of OtError

(* The table bound to the first m bytes of its image: its spans and both coverages lie in them, so its
   query is a proven read of any image of at least m bytes, with no comparison. *)
datavtype GposMarkLigatureOf(m:int) =
    | {a,g,t:nat} GposMarkLigatureAt(m) of (
          GposMarkInfoOf(m, a, g),
          OtAnchorCache(a, a),
          GposLigatureGroups(g, g),
          OtAnchorCache(t, t)
      )

datavtype GposMarkLigatureBoundRead(m:int) =
    | MarkLigatureBoundAccepted(m) of GposMarkLigatureOf(m)
    | MarkLigatureBoundRejected(m) of OtError

typedef GposMarkLigatureView = @{
    matched = bool,
    mark = OtAnchorSlot,
    target = OtAnchorSlot,
    markClass = natLte(65535),
    components = natLte(65535)
}
