staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
(* Two anchor rows (entry, exit) per covered glyph: n = 2*t. *)
datavtype GposCursive = {t,n,g:nat | n == 2*t} GposCursive of (OtCoverageInfoOf(t),int(g),OtAnchorCache(n,n))
datavtype GposCursiveRead = CursiveAccepted of GposCursive | CursiveRejected of OtError
typedef GposCursiveView = @{matched=bool,entry=OtAnchorSlot,exit=OtAnchorSlot}
typedef GposCursivePair = @{matched=bool,exit=OtAnchorSlot,entry=OtAnchorSlot}
