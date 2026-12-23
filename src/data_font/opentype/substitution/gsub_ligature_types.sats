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
    glyphs = OtGlyphCount,
    maximum = natLte(65535)
}

typedef GsubLigatureInfoOf(m:int) = [c:nat] GsubLigatureInfoAt(m, c)

typedef GsubLigatureInfo = [m:nat] GsubLigatureInfoOf(m)

datavtype GsubLigatureBoundRead(m:int) =
      LigaturesBoundAccepted(m) of GsubLigatureInfoOf(m)
    | LigaturesBoundRejected(m) of OtError

(* components is the rule's component count, a uint16 (0 when nothing matched). *)
typedef GsubLigatureResult = @{
    matched = bool,
    glyph = natLte(65535),
    components = natLte(65535)
}

(* The set of a slot opened in the first m bytes of the image: its c rule offsets lie inside its span after the
   count word. A set that is not held is none of a validated table. *)
typedef GsubLigatureSetIn(m:int) = [b:bool][o,l,c:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    c <= 65535;
    ~b || 2 + 2 * c <= l
] @{
    held = bool(b),
    span = OtSpanAt(o, l),
    count = int(c)
}

(* A rule opened the same way: the glyph word, the count z of its components and the z - 1 components after the
   first lie inside its span. *)
typedef GsubLigatureRuleIn(m:int) = [b:bool][o,l,z:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    z <= 65535;
    ~b || (1 <= z && 2 + 2 * z <= l)
] @{
    held = bool(b),
    span = OtSpanAt(o, l),
    size = int(z)
}

(* The last three: the image read with does not hold a set, the offset of a rule or a rule of the validated
   table. *)
datatype GsubLigatureMatchStatus =
      LigatureHit
    | LigatureMiss
    | LigatureBudget
    | LigatureTableOutside
    | LigatureOffsetOutside
    | LigatureRuleOutside

typedef GsubLigatureMatch = @{
    status = GsubLigatureMatchStatus,
    result = GsubLigatureResult
}

datatype GsubLigatureInputStatus =
      LigationInputReady
    | LigationInputBudget
    | LigationInputTableOutside
    | LigationInputOffsetOutside

typedef GsubLigatureInputBound = @{
    maximum = natLte(65535),
    status = GsubLigatureInputStatus
}
