staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/native/shape/native_shape_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/unicode/unicode_property.sats"

(* Parse once per immutable face. The owning Font invalidates the cache before
   replacing its exact source bytes; caches/schedules never own duplicate faces. *)
fun native_shape_cache_parse{nb:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    font: FaceId
):<1> NativeShapeCacheRead
(* The GSUB lookups of the face that only delete glyphs: the shaping leaves them out. *)
fun native_shape_cache_inert(cache: !NativeShapeCache):<1> Nat
fun native_shape_cache_dispose(cache: NativeShapeCache):<1> void
fun native_shape_plan_parse{nb:nat}(
    b: !BufN(nb),
    cache: !NativeShapeCache,
    request: OtShapeRequest,
    masks: OtShapeMasks
):<1> NativeShapePlanRead
fun native_shape_plan_dispose(plan: NativeShapePlan):<1> void
(* Plan cache: take a plan equal to (request, masks) from the face cache or parse
   one; give it back with native_shape_plan_keep after shaping. *)
fun native_shape_plan_take{nb:nat}(
    b: !BufN(nb),
    cache: !NativeShapeCache,
    request: OtShapeRequest,
    masks: OtShapeMasks
):<1> NativeShapePlanRead
fun native_shape_plan_keep(cache: !NativeShapeCache, plan: NativeShapePlan):<1> void
fun native_shape_plans_dispose(plans: NativePlanCache):<1> void
fun native_shape_plans_count(cache: !NativeShapeCache):<> [n:nat] int(n)
fun native_shape_text_parse(
    dir: !SfntCharMap,
    plan: !NativeShapePlan,
    normalization: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarText
):<1> NativeShapeTextRead
fun native_shape_text_dispose(text: NativeShapeText):<1> void
fun native_shape_text_parse_range(
    dir: !SfntCharMap,
    plan: !NativeShapePlan,
    normalization: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarText,
    start: Nat,
    finish: Nat
):<1> NativeShapeTextRead
(* Input is a prepared, itemized, original-source-mapped render view.
   This facade does not invent paragraph direction, choose fonts or wrap lines.
   External Arabic context preserves joining across item/font boundaries. *)
fun native_shape_run{nb:nat}(
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    cache: !NativeShapeCache,
    plan: !NativeShapePlan,
    data: !NativeShapeData,
    text: !NativeShapeText,
    context: ArabicContext,
    scale: NativeShapeScale
):<1> NativeShapeRead
(* The error of a run refused for the reason, before its stages: none of them has failed. *)
fun native_shape_error(reason: NativeShapeFailure):<> NativeShapeError
fun native_shape_data_dispose(data: NativeShapeData):<1> void
