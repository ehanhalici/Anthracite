#include "data_font/private/font_text_internal.hats"
staload "effect/need.sats"

implement font_text_session_release(state) =
    case+ state of
    | ~None_vt() => ()
    | ~Some_vt(session) => let
            val+ ~FontTextSession(assets, cache, primary, fallback, metrics, spare) = session
            val () = buf_free(spare)
            val () = font_text_metrics_dispose(metrics)
            val () = font_text_cache_release(cache)
        in
            native_text_assets_dispose(assets)
        end

fun inactive(state: !Option_vt(FontTextSession)): bool =
    case+ state of
    | None_vt() => true
    | Some_vt(session) => false

staload "data_font/resources/font_registry.sats"

fun enable_session(
    f: !Font,
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES),
    trace: bool,
    compact: bool
): FontTextEnable = let
    val state = font_text_take(f)
    val off = inactive(state)
    val () = font_text_put(f, state)
in
    if not(off) then let
        val () = answers_free(files)
    in
        FontTextAlreadyEnabled()
    end else
        case+ native_text_assets_load(location, files) of
        | ~NativeAssetsRejected(error) => FontTextAssetsFailed(error)
        | ~NativeAssetsAccepted(assets) => let
                val primary = font_registry_next()
                val fallback = font_registry_next()
                val metrics = (
                    if compact then
                        font_text_metrics_make_small(trace)
                    else
                        font_text_metrics_make(trace)
                ): FontTextMetrics
                val () = font_text_put(
                    f,
                    Some_vt(FontTextSession(
                        assets,
                        None_vt(),
                        primary,
                        fallback,
                        metrics,
                        buf_make(256)
                    ))
                )
            in
                FontTextEnabled()
            end
end

implement font_text_enable(f, location, files) = enable_session(f, location, files, false, false)

implement font_text_enable_worker(f, location, files) =
    enable_session(f, location, files, false, true)

implement font_text_enable_traced(f, location, files, trace) =
    enable_session(f, location, files, trace, false)

implement font_text_active(f) = let
    val state = font_text_take(f)
    val off = inactive(state)
    val () = font_text_put(f, state)
in
    not(off)
end
