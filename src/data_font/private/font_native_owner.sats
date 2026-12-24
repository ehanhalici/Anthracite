staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/native/shape/native_shape_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_context_types.sats"
staload "data_font/native/text/native_text_items_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"

fun font_native_cache_release(slot: Option_vt(NativeShapeCache)):<1> void
fun font_native_cache_reset(slot: &Option_vt(NativeShapeCache) >> _):<1> void
fun font_native_generation_next(value: Nat):<> Nat
fun font_shape_native_item(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    face: FontGlyphFace,
    font: FaceId,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale
):<1> FontNativeRead
(* Conservative whole-item candidate check. Does not split an EGC or borrow
   Font's bytes beyond the call; shaping success is a separate condition. *)
fun font_native_item_covered(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem,
    face: FontGlyphFace
):<1> bool
(* A call that parses the face's cache leaves in inert the lookups the cache leaves out
   (native_shape_cache_inert), and in dropped the broken tables it was made without, once per cache;
   any other call leaves both as they were. *)
fun font_native_slot_shape(
    slot: &Option_vt(NativeShapeCache) >> _,
    dir: !SfntCharMap,
    b: !Buf,
    info: SfntInfo,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    token: FontNativeToken,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale,
    inert: &Nat >> Nat,
    dropped: &DroppedTables(0) >> DroppedTablesAny
):<1> FontNativeRead
fun font_native_primary_shape(
    slot: &Option_vt(NativeShapeCache) >> _,
    dir: !SfntCharMap,
    b: !Buf,
    info: SfntMetadata,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    token: FontNativeToken,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale,
    inert: &Nat >> Nat,
    dropped: &DroppedTables(0) >> DroppedTablesAny
):<1> FontNativeRead
fun font_native_fallback_shape(
    slot: &Option_vt(NativeShapeCache) >> _,
    dir: !SfntCharMap,
    b: &Option_vt(Buf) >> _,
    info: SfntMetadata,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    token: FontNativeToken,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale,
    inert: &Nat >> Nat,
    dropped: &DroppedTables(0) >> DroppedTablesAny
):<1> FontNativeRead
