staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"

(* Two anchor rows (entry, exit) per covered glyph: n = 2*t, and t is a uint16 (the parse's count). *)
(* The coverage is bound to the first m bytes of the image the subtable was parsed from (image = m). *)
datavtype GposCursiveOf(m:int) =
    {t,n,g:nat | n == 2 * t; t <= 65535} GposCursiveAt(m) of (
        OtCoverageBoundOf(m, t),
        int(g),
        OtAnchorCache(n, n)
    )

datavtype GposCursiveBoundRead(m:int) =
      CursiveBoundAccepted(m) of GposCursiveOf(m)
    | CursiveBoundRejected(m) of OtError

typedef GposCursiveView = @{
    matched = bool,
    entry = OtAnchorSlot,
    exit = OtAnchorSlot
}

typedef GposCursivePair = @{
    matched = bool,
    exit = OtAnchorSlot,
    entry = OtAnchorSlot
}
