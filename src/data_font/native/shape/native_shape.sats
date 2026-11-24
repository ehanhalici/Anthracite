staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/native/shape/native_shape_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/unicode/unicode_property.sats"
(* Parse once per immutable face. The owning Font invalidates the cache before
   replacing its exact source bytes; caches/schedules never own duplicate faces. *)
fun native_shape_cache_parse(b: !Buf,info: SfntInfo,font: int): NativeShapeCacheRead
fun native_shape_cache_parse_in{nb:nat}(b: !BufN(nb),info: SfntInfo,font: int): NativeShapeCacheRead
fun native_shape_cache_dispose(cache: NativeShapeCache): void
fun native_shape_plan_parse(b: !Buf,cache: !NativeShapeCache,request: OtShapeRequest,masks: OtShapeMasks): NativeShapePlanRead
fun native_shape_plan_parse_in{nb:nat}(b: !BufN(nb),cache: !NativeShapeCache,request: OtShapeRequest,masks: OtShapeMasks): NativeShapePlanRead
fun native_shape_plan_dispose(plan: NativeShapePlan): void
(* Plan cache: take a plan equal to (request, masks) from the face cache or parse
   one; give it back with native_shape_plan_keep after shaping. *)
fun native_shape_plan_take(b: !Buf,cache: !NativeShapeCache,request: OtShapeRequest,masks: OtShapeMasks): NativeShapePlanRead
fun native_shape_plan_take_in{nb:nat}(b: !BufN(nb),cache: !NativeShapeCache,request: OtShapeRequest,masks: OtShapeMasks): NativeShapePlanRead
fun native_shape_plan_keep(cache: !NativeShapeCache,plan: NativeShapePlan): void
fun native_shape_plans_dispose(plans: NativePlanCache): void
fun native_shape_plans_count(cache: !NativeShapeCache): [n:nat] int(n)
fun native_shape_text_parse{nb:nat}(b: !BufN(nb),info: SfntInfo,plan: !NativeShapePlan,normalization: !NormalizationData,
  mcm: !PropertyMap(9),source: !ScalarText): NativeShapeTextRead
fun native_shape_text_dispose(text: NativeShapeText): void
fun native_shape_text_parse_range{nb:nat}(b: !BufN(nb),info: SfntInfo,plan: !NativeShapePlan,normalization: !NormalizationData,
  mcm: !PropertyMap(9),source: !ScalarText,start: int,finish: int): NativeShapeTextRead
(* Input is a prepared, itemized, original-source-mapped render view.
   This facade does not invent paragraph direction, choose fonts or wrap lines.
   External Arabic context preserves joining across item/font boundaries. *)
fun native_shape_run{nb:nat}(b: !BufN(nb),info: SfntInfo,cache: !NativeShapeCache,plan: !NativeShapePlan,data: !NativeShapeData,
  text: !NativeShapeText,context: ArabicContext,scale: NativeShapeScale): NativeShapeRead
fun native_shape_data_dispose(data: NativeShapeData): void
