staload "mem.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/native/shape/native_shape_types.sats"

fun pipeline_bytes(text: string): Buf
fun pipeline_range_cases(assets: !NativeTextAssets): [ne:nat] int(ne)
fun pipeline_context_cases(assets: !NativeTextAssets): [ne:nat] int(ne)
fun pipeline_coverage_cases(assets: !NativeTextAssets): [ne:nat] int(ne)
fun pipeline_shape_cases(
    assets: !NativeTextAssets,
    latin: !SfntFace,
    arabic: !SfntFace
): [ne:nat] int(ne)
fun pipeline_note_cases(
    assets: !NativeTextAssets,
    latin: !SfntFace,
    arabic: !SfntFace,
    path: string
): [ne:nat] int(ne)
fun pipeline_joined_case(
    assets: !NativeTextAssets,
    arabic: !SfntFace,
    cache: !NativeShapeCache
): [ne:nat] int(ne)
