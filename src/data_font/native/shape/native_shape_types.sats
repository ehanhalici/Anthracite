staload "mem.sats"
staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_engine_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"

(* The layout tables and the graphs of a face cache are bound to the first m bytes of the image the cache was
   parsed from: one m for the cache (NativeShapeMetadata), no length of their own. *)
datavtype NativeSubstitutionOf(m:int) =
      NativeSubMissing(m)
    | {fc:nat} NativeSubTables(m) of (
          OtLayoutTableAt(1, m, fc),
          OtSubstitutionGraphOf(m),
          GlyphSubstitutionSlot
      )

datavtype NativePositioningOf(m:int) =
      NativePosMissing(m)
    | {fc:nat} NativePosTables(m) of (OtLayoutTableAt(2, m, fc), OtPositionGraphOf(m))

(* The one image length m of a face cache (the image it was parsed from), beside the metadata, whose mark
   sets were read from the first k <= m bytes of that image. The shaping entry compares m with the image it
   reads once per call. *)
datavtype NativeShapeMetadata(m:int) =
    {k:nat | k <= m} NativeShapeMetadata(m) of (int(m), GlyphMetadataOf(k))

typedef NativeFaceIdentity = @{
    font = FaceId,
    glyphs = OtGlyphCount,
    units = SfntUnits
}

datavtype NativeSubPlan =
      NativeSubNoPlan
    | {n:nat} NativeSubPlan of OtShapeSchedule(1, n)

datavtype NativePosPlan =
      NativePosNoPlan
    | {n:nat} NativePosPlan of OtShapeSchedule(2, n)

typedef NativePlanInfo = @{
    face = NativeFaceIdentity,
    request = OtShapeRequest,
    masks = OtShapeMasks
}

datavtype NativeShapePlan =
    NativeShapePlan of (NativeSubPlan, NativePosPlan, NativePlanInfo)

(* Most recently used plans of one face; a plan's own info is its key. A cache keeps at most
   NATIVE_PLAN_CACHE_ENTRIES plans: native_shape_plan_keep drops the oldest past that. *)
#define NATIVE_PLAN_CACHE_ENTRIES 64

datavtype NativePlans(n:int) =
      NativePlansEmpty(0)
    | {n:nat} NativePlansCons(n + 1) of (NativeShapePlan, NativePlans(n))

vtypedef NativePlanCache = [n:nat | n <= NATIVE_PLAN_CACHE_ENTRIES] NativePlans(n)

datavtype NativeShapeCache =
    {m:nat} NativeShapeCache of (
        NativeShapeMetadata(m),
        NativeSubstitutionOf(m),
        NativePositioningOf(m),
        NativeFaceIdentity,
        NativePlanCache
    )

(* The broken tables a cache was made without, newest first: each is shaped as one the face does not
   have. Linear, so the parse's caller reports them. *)
datavtype DroppedTables(n:int) =
      DroppedNone(0)
    | {n:nat} DroppedTable(n + 1) of (FaceTable, OtErrorReason, DroppedTables(n))

vtypedef DroppedTablesAny = [n:nat] DroppedTables(n)

(* Rejected only for a face without glyphs. *)
datavtype NativeShapeCacheRead =
      NativeCacheAccepted of (NativeShapeCache, DroppedTablesAny)
    | NativeCacheRejected of OtError

datavtype NativeShapePlanRead =
      NativePlanAccepted of NativeShapePlan
    | NativePlanRejected of OtError
    (* the image is shorter than the one the cache was parsed from *)
    | NativePlanImageShort

datavtype NativeShapeText =
    NativeShapeText of (ScalarText, OtShapeProfile)

datavtype NativeShapeTextRead =
      NativeTextAccepted of NativeShapeText
    | NativeTextRejected of NormalizationError

datavtype NativeSubRead(m:int) =
      NativeSubAccepted(m) of NativeSubstitutionOf(m)
    | NativeSubRejected(m) of OtError

datavtype NativePosRead(m:int) =
      NativePosAccepted(m) of NativePositioningOf(m)
    | NativePosRejected(m) of OtError

datavtype NativeSubPlanRead =
      NativeSubPlanAccepted of NativeSubPlan
    | NativeSubPlanRejected of OtError

datavtype NativePosPlanRead =
      NativePosPlanAccepted of NativePosPlan
    | NativePosPlanRejected of OtError

datavtype NativeShapeData =
    NativeShapeData of (UnicodeDb, PropertyMap(6), PropertyMap(8), PropertyMap(3))

(* NativeShapeImage: the image is shorter than the one the cache was parsed from. *)
datatype NativeShapeFailure =
      NativeShapeFace
    | NativeShapeImage
    | NativeShapeNominal
    | NativeShapeSubstitution
    | NativeShapePositioning

typedef NativeShapeError = @{
    reason = NativeShapeFailure,
    edit = GlyphEditStatus,
    substitution = GlyphPassStatus,
    position = GlyphPositionStatus
}

datavtype NativeShapeRead =
      NativeShapeAccepted of GlyphPositioned(1)
    | NativeShapeRejected of NativeShapeError

typedef NativeShapeScale = @{
    xPpem = FontPx,
    yPpem = FontPx
}
