staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/native/shape/native_shape_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stage_types.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"

fun native_shape_sub_cache{nb,k:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    m: !GlyphMetadataOf(k),
    font: FaceId,
    glyphs: OtGlyphCount
):<1> NativeSubRead(nb)
fun native_shape_pos_cache{nb,k:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    m: !GlyphMetadataOf(k),
    font: FaceId,
    glyphs: OtGlyphCount
):<1> NativePosRead(nb)
fun native_shape_sub_dispose{m:nat}(t: NativeSubstitutionOf(m)):<1> void
fun native_shape_pos_dispose{m:nat}(t: NativePositioningOf(m)):<1> void
(* The cache was parsed from the first m bytes of its image: a plan is parsed with an image of nb >= m bytes
   only, the one comparison of a plan parse (native_shape_plan_parse), after which every span of the layout
   tables is a proven read. *)
fun native_shape_sub_plan{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !NativeSubstitutionOf(m),
    info: NativePlanInfo
):<1> NativeSubPlanRead
fun native_shape_pos_plan{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !NativePositioningOf(m),
    info: NativePlanInfo
):<1> NativePosPlanRead
(* The log of a cache read with an image shorter than the one it was parsed from (shaping call and plan parse
   share it). *)
fun native_shape_image_refused():<1> void
fun native_shape_sub_plan_dispose(t: NativeSubPlan):<1> void
fun native_shape_pos_plan_dispose(t: NativePosPlan):<1> void
fun native_shape_direction(r: OtShapeRequest):<> GlyphPositionDirection
fun native_shape_error(reason: NativeShapeFailure):<> NativeShapeError
fun native_shape_prepare(
    data: !NativeShapeData,
    plan: !NativeShapePlan,
    context: ArabicContext,
    run: GlyphRun(0)
):<1> GlyphRun(1)
(* The cache was parsed from the first m bytes of its image (its metadata from the first k <= m): the
   caller proved m <= nb, so the stages below make no comparison. *)
fun native_shape_substitute{nb,m,k:nat | k <= m; m <= nb}(
    b: !BufN(nb),
    md: !GlyphMetadataOf(k),
    sub: &NativeSubstitutionOf(m) >> NativeSubstitutionOf(m),
    plan: !NativeShapePlan,
    run: GlyphRun(1)
):<1> GlyphSubstitutionStageResult
fun native_shape_position{nb,m,k:nat | k <= m; m <= nb}(
    b: !BufN(nb),
    md: !GlyphMetadataOf(k),
    pos: !NativePositioningOf(m),
    plan: !NativeShapePlan,
    p: GlyphPositioned(0)
):<1> GlyphPositionStageResult
fun native_shape_positioned{nb,m,k:nat | k <= m; m <= nb}(
    b: !BufN(nb),
    info: SfntInfo,
    md: !GlyphMetadataOf(k),
    pos: !NativePositioningOf(m),
    plan: !NativeShapePlan,
    run: GlyphRun(1),
    scale: NativeShapeScale
):<1> NativeShapeRead

datavtype NativeShapeCleared =
      NativeShapeClearDone of GlyphPositioned(0)
    | NativeShapeClearBroken of GlyphPositioned(0)

fun native_shape_clear_advances{k:nat}(
    md: !GlyphMetadataOf(k),
    p: GlyphPositioned(0)
):<1> NativeShapeCleared
fun native_shape_profile_equal(a: OtShapeProfile, b: OtShapeProfile):<> bool
