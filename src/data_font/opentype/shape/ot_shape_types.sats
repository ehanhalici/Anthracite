staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"

datatype OtShapeProfile =
      ShapeCommonHorizontal
    | ShapeArabicHorizontal

datatype OtShapeStage =
      ShapeVariation
    | ShapeComposition
    | ShapeIsolated
    | ShapeFinal
    | ShapeMedial
    | ShapeInitial
    | ShapeRequiredLigatures
    | ShapeContextual
    | ShapeStandard
    | ShapePositioning

datatype OtShapeDirection =
      ShapeLTR
    | ShapeRTL

datatype OtShapeLanguage =
    ShapeDefaultLanguage

typedef OtShapeRequest = @{
    profile = OtShapeProfile,
    script = OtTag,
    language = OtShapeLanguage,
    direction = OtShapeDirection
}

typedef OtShapeMasks = @{
    initial = uint,
    medial = uint,
    final = uint,
    isolated = uint,
    mirror = uint
}

typedef OtShapeLookup = @{
    lookup = natLte(65535),
    stage = OtShapeStage,
    selection = GlyphSelection
}

(* The font, its glyph count and the row count n of the schedule. *)
typedef OtShapeInfoOf(n:int) = @{
    font = FaceId,
    glyphs = OtGlyphCount,
    count = int(n)
}

(* The lookup count n is a static index: a lookup row is read by an index proven below it. *)
datavtype OtShapeSchedule(kind:int,n:int) =
    {n:nat | n <= SZ_MAX} OtShapeSchedule(kind, n) of (
        arrayptr(OtShapeLookup, n),
        int(n),
        OtShapeInfoOf(n)
    )

datavtype OtShapeRead(kind:int) =
      {n:nat} ShapeAccepted(kind) of OtShapeSchedule(kind, n)
    | ShapeRejected(kind) of OtError
