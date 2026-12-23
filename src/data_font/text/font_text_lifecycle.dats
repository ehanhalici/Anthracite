#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "effect/need.sats"
staload "flag.sats"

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

fn inactive(state: !Option_vt(FontTextSession)):<> bool =
    case+ state of
    | None_vt() => true
    | Some_vt(session) => false

staload "data_font/resources/font_registry.sats"

(* The width-measure table of a session: the full one of the main session or the small one of a worker session. *)
datatype MetricsSize =
      FullMetrics
    | SmallMetrics

fn enable_session(
    f: !Font,
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES),
    trace: Toggle,
    size: MetricsSize
):<1> FontTextEnable = let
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
                val primary = font_registry_take(f)
                val fallback = font_registry_take(f)
                val metrics = (
                    case+ size of
                    | FullMetrics() => font_text_metrics_make(trace)
                    | SmallMetrics() => font_text_metrics_make_small(trace)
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

implement font_text_enable(f, location, files) =
    enable_session(f, location, files, Off(), FullMetrics())

implement font_text_enable_worker(f, location, files) =
    enable_session(f, location, files, Off(), SmallMetrics())

implement font_text_enable_traced(f, location, files, trace) =
    enable_session(f, location, files, trace, FullMetrics())

implement font_text_active(f) = let
    val state = font_text_take(f)
    val off = inactive(state)
    val () = font_text_put(f, state)
in
    not(off)
end
