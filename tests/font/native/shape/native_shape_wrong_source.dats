#include "data_font/native/shape/native_shape_internal.hats"

fun illegal{nb:nat}(
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    cache: !NativeShapeCache,
    plan: !NativeShapePlan,
    data: !NativeShapeData,
    source: !ScalarText,
    context: ArabicContext,
    scale: NativeShapeScale
): NativeShapeRead = native_shape_run(dir, b, info, cache, plan, data, source, context, scale)
