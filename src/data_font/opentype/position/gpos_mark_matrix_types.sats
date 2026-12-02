staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"

datatype GposMarkMatrixDomain(int) =
      MarkToBase(4)
    | MarkToMark(6)

datavtype GposMarkMatrixHeader(m:int) =
    | {a,g:nat} MarkMatrixHeaderAccepted(m) of GposMarkInfoOf(m, a, g)
    | MarkMatrixHeaderRejected(m) of OtError

datavtype GposMarkMatrix(kind:int) =
    | {m,a,g,t:nat} GposMarkMatrix(kind) of (
          GposMarkMatrixDomain(kind),
          GposMarkInfoOf(m, a, g),
          OtAnchorCache(a, a),
          OtAnchorCache(t, t)
      )

datavtype GposMarkMatrixRead(kind:int) =
    | MarkMatrixAccepted(kind) of GposMarkMatrix(kind)
    | MarkMatrixRejected(kind) of OtError

typedef GposMarkMatrixView = @{
    matched = bool,
    mark = OtAnchorSlot,
    target = OtAnchorSlot,
    markClass = int
}
