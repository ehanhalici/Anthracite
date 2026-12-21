staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"

datatype GposMarkMatrixDomain(int) =
      MarkToBase(4)
    | MarkToMark(6)

(* An accepted header carries its target row count: classes * target glyphs, rows inside the target
   array. *)
datavtype GposMarkMatrixHeader(m:int) =
    | {a,g:nat}{p:nat | 2 + 2 * p <= SZ_MAX} MarkMatrixHeaderAccepted(m) of (
          GposMarkInfoOf(m, a, g),
          int(p)
      )
    | MarkMatrixHeaderRejected(m) of OtError

(* The table bound to the first m bytes of its image: its spans and both coverages lie in them, so its
   query is a proven read of any image of at least m bytes, with no comparison. *)
datavtype GposMarkMatrixOf(kind:int,m:int) =
    | {a,g,t:nat} GposMarkMatrixAt(kind, m) of (
          GposMarkMatrixDomain(kind),
          GposMarkInfoOf(m, a, g),
          OtAnchorCache(a, a),
          OtAnchorCache(t, t)
      )

datavtype GposMarkMatrixBoundRead(kind:int,m:int) =
    | MarkMatrixBoundAccepted(kind, m) of GposMarkMatrixOf(kind, m)
    | MarkMatrixBoundRejected(kind, m) of OtError

typedef GposMarkMatrixView = @{
    matched = bool,
    mark = OtAnchorSlot,
    target = OtAnchorSlot,
    markClass = natLte(65535)
}
