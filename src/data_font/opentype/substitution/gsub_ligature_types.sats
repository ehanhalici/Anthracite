staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* A ligature subtable bound to the first m bytes of its image (image = m): its span inside them, the
   set offset words (after the head bytes) inside the span, the coverage bound to the same image. *)
typedef GsubLigatureInfoOf(m:int) = [o,l,h,c:nat | o + l <= m; h + 2 * c <= l] @{
    image = int(m),
    span = OtSpanAt(o, l),
    head = int(h),
    coverage = OtCoverageBound(m),
    count = int(c),
    glyphs = int,
    maximum = int
}

typedef GsubLigatureInfo = [m:nat] GsubLigatureInfoOf(m)

datavtype GsubLigatureBoundRead(m:int) =
      LigaturesBoundAccepted(m) of GsubLigatureInfoOf(m)
    | LigaturesBoundRejected(m) of OtError

datavtype GsubLigatures =
    {m:nat} GsubLigatures of GsubLigatureInfoOf(m)

datavtype GsubLigaturesRead =
      LigaturesAccepted of GsubLigatures
    | LigaturesRejected of OtError

typedef GsubLigatureResult = @{
    matched = bool,
    glyph = int,
    components = int,
    rule = int
}

datatype GsubLigatureMatchStatus =
      LigatureHit
    | LigatureMiss
    | LigatureBudget

typedef GsubLigatureMatch = @{
    status = GsubLigatureMatchStatus,
    result = GsubLigatureResult
}

datatype GsubLigatureInputStatus =
      LigationInputReady
    | LigationInputBudget

typedef GsubLigatureInputBound = @{
    maximum = int,
    status = GsubLigatureInputStatus
}
