staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"

typedef GposLigatureGroup = @{
    span = OtSpan,
    components = Nat,
    start = int,
    floor = int
}

datavtype GposLigatureGroups(int,int) =
    | {n,i:nat | i <= n}{l:addr} GposLigatureGroups(n, i) of (
          arrayptr(GposLigatureGroup, l, n),
          int(n),
          int(i)
      )

datavtype GposLigatureGroupsRead(n:int) =
    | LigatureGroupsAccepted(n) of (GposLigatureGroups(n, n), int)
    | LigatureGroupsRejected(n) of OtError

datavtype GposLigatureAnchorPartial(n:int) =
    | {i:nat | i <= n} LigatureAnchorsPartial(n) of OtAnchorCache(n, i)
    | LigatureAnchorsRejected(n) of OtError

datavtype GposMarkLigature =
    | {m,a,g,t:nat} GposMarkLigature of (
          GposMarkInfoOf(m, a, g),
          OtAnchorCache(a, a),
          GposLigatureGroups(g, g),
          OtAnchorCache(t, t)
      )

datavtype GposMarkLigatureRead =
      MarkLigatureAccepted of GposMarkLigature
    | MarkLigatureRejected of OtError

typedef GposMarkLigatureView = @{
    matched = bool,
    mark = OtAnchorSlot,
    target = OtAnchorSlot,
    markClass = int,
    components = int
}
