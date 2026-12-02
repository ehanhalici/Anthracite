staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* A ligature subtable bound to the first m bytes of its image (image = m): its span inside them, the
   set offset words (after the head bytes) inside the span, the coverage bound to the same image. The
   coverage total is the set count (a parse fact), so the slot of a covered glyph is a set: a proven
   read. The maximum is a rule's component count, a uint16. *)
typedef GsubLigatureInfoAt(m:int,c:int) = [o,l,h:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    c >= 0;
    h + 2 * c <= l
] @{
    image = int(m),
    span = OtSpanAt(o, l),
    head = int(h),
    coverage = OtCoverageBoundOf(m, c),
    count = int(c),
    glyphs = int,
    maximum = natLte(65535)
}

typedef GsubLigatureInfoOf(m:int) = [c:nat] GsubLigatureInfoAt(m, c)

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
