staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_context_types.sats"
staload "data_font/native/text/native_text_items_types.sats"

fun native_font_suite(r: !Rend): [ne:nat] int(ne)
fun native_font_cases{n:nat}{c:pos}(
    r: !Rend,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContextsOf(c),
    items: !NativeTextItemsOf(n)
): [ne:nat] int(ne)
fun native_span_cases(r: !Rend, assets: !NativeTextAssets): [ne:nat] int(ne)
fun native_span_boundary_cases(r: !Rend, assets: !NativeTextAssets): [ne:nat] int(ne)
fun native_text_service_cases(r: !Rend): [ne:nat] int(ne)
fun native_text_cache_cases(f: !Font): [r:nat | r <= 1] int(r)
fun native_text_note_cases(f: !Font, r: !Rend): [ne:nat] int(ne)
fun native_span_partition_cases(r: !Rend, assets: !NativeTextAssets): [ne:nat] int(ne)
fun native_span_missing_cases(r: !Rend, assets: !NativeTextAssets): [ne:nat] int(ne)
fun native_workspace_startup_case(r: !Rend): [r:nat | r <= 1] int(r)
fun native_doc_navigation_cases(): [ne:nat] int(ne)
fun native_font_registry_cases(): [r:nat | r <= 1] int(r)
