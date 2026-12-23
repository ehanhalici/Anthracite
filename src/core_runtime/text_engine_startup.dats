#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/font_files.sats"
staload "core_runtime/work_publish.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "config/conf.sats"
staload "core_runtime/config_io.sats"
staload "mem.sats"

(* A failed start is a value: the caller (application) ends the session
   instead of the process aborting here. *)
fn engine_state(f: !Font):<1> EngineStart =
    if font_text_active(f) then
        EngineReady()
    else
        EngineInactive()

fn pool_started(f: !Font):<1> EngineStart = let
    (* The worker pool is created once here and lives until the process exits. *)
    val workers = workers_ensure()
    val () = println!("event=worker_pool workers=", workers, " chunk_bytes=", workers_chunk_bytes())
in
    engine_state(f)
end

fn activated(f: !Font, result: FontTextEnable):<1> EngineStart =
    case+ result of
    | ~FontTextEnabled() => let
            val () = println!(
                "event=text_engine engine=native unicode=18.0.0 layout=shared_span document_rows=projected_pixel wrap=shared_body height=shared_body caret=shared_body status=ready"
            )
        in
            pool_started(f)
        end
    | ~FontTextAlreadyEnabled() => let
            val () = println!("event=text_engine engine=native status=already_ready")
        in
            pool_started(f)
        end
    | ~FontTextAssetsFailed(error) => let
            val () = println!(
                "event=text_engine engine=native status=failed reason=unicode_assets detail=",
                error.detail
            )
        in
            EngineNoAssets()
        end

fn engine_started(pf: !Ingress | f: !Font, trace: bool):<1> EngineStart =
    case+ workspace_arabic_font_start(pf | f) of
    | ~FaceLoadFailed(_) => EngineNoArabicFace()
    | ~FaceLoaded() => let
            val () = workspace_symbol_font_start(pf | f)
            val () = workspace_emoji_font_start(pf | f)
            val location = workspace_text_location(pf | )
        in
            activated(f, font_text_start(pf | f, location, trace))
        end

implement workspace_system_fallback(pf | f) =
    if font_has_fallback(f) then
        ()
    else
        case+ ingress_font_path(pf | FontQueryArabic()) of
        | ~FontPathNone() => ()
        | ~FontPathFound(path) => let
                val () = (
                    case+ font_load_fallback_file(pf | f, buf_cstr(path)) of
                    | ~FaceLoaded() => ()
                    | ~FaceLoadFailed(_) => println!("event=font_fallback status=unavailable")
                )
            in
                buf_free(path)
            end

(* A primary face that loaded, with fontconfig's Arabic face when it brought no fallback face. *)
fn with_fallback(pf: !Ingress | f: !Font, load: FaceLoad):<1> FaceLoad =
    case+ load of
    | ~FaceLoadFailed(use) => FaceLoadFailed(use)
    | ~FaceLoaded() => let
            val () = workspace_system_fallback(pf | f)
        in
            FaceLoaded()
        end

implement workspace_use_font_file(pf | f, path) =
    with_fallback(pf | f, font_load_file(pf | f, path))

(* The primary face: the embedded default (with its style faces); fontconfig's monospace face is
   the last resort when that one does not load. *)
fn primary_loaded(pf: !Ingress | f: !Font):<1> FaceLoad =
    case+ with_fallback(pf | f, font_load_default(pf | f)) of
    | ~FaceLoaded() => FaceLoaded()
    | ~FaceLoadFailed(use) => (
            case+ ingress_font_path(pf | FontQueryMono()) of
            | ~FontPathNone() => FaceLoadFailed(use)
            | ~FontPathFound(path) => let
                    val load = workspace_use_font_file(pf | f, buf_cstr(path))
                    val () = buf_free(path)
                in
                    load
                end
        )

implement engine_ready(start) =
    case+ start of
    | EngineReady() => true
    | EngineNoPrimaryFace() => false
    | EngineNoArabicFace() => false
    | EngineNoAssets() => false
    | EngineInactive() => false

implement workspace_font_start(pf | f) = let
    (* why: the sort is the application's concern; it also logs rejected fields *)
    val @(_, run) = config_load_choices_quiet(pf | )
    val trace = ingress_env_switch(
        pf | "ANTHRACITE_TRACE_METRIC_MISSES",
        opt_on(run, OptTraceMetrics),
        "trace_metric_misses_off"
    )
in
    (* The face is not a setting: the embedded IBM Plex Mono, fontconfig's only if it fails.
     Without any face there is no text engine to run the editor on (the bitmap fallback is gone). *)
    case+ primary_loaded(pf | f) of
    | ~FaceLoaded() => engine_started(pf | f, trace)
    | ~FaceLoadFailed(_) => let
            val () = println!("event=text_engine engine=native status=failed reason=primary_font")
        in
            EngineNoPrimaryFace()
        end
end

(* A failure is logged once, by the main thread's own start (activated); the worker stays quiet
   and runs without the engine. A missing symbol or emoji face leaves its glyphs missing. *)
implement workspace_worker_text_start(w | f) = let
    val symbol = workspace_symbol_font_path_worker(w | )
    val () = face_load_free(font_worker_load_symbol_file(w | f, symbol))
    val emoji = workspace_emoji_font_path_worker(w | )
    val () = face_load_free(font_worker_load_emoji_file(w | f, emoji))
in
    case+ font_worker_text_start(w | f, workspace_text_location_worker(w | )) of
    | ~FontTextEnabled() => engine_state(f)
    | ~FontTextAlreadyEnabled() => engine_state(f)
    | ~FontTextAssetsFailed(_) => EngineNoAssets()
end

(* The faces and the engine of a worker's Font. *)
fn worker_started(w: !WorkerIngress | f: !Font, primary: !Buf, fallback: !Buf):<1> EngineStart =
    if buf_len(primary) = 0 then
        EngineNoPrimaryFace()
    else
        case+ font_worker_load_file(w | f, buf_cstr(primary)) of
        | ~FaceLoadFailed(_) => EngineNoPrimaryFace()
        | ~FaceLoaded() => let
                (* a fallback face that does not load leaves its glyphs missing *)
                val () =
                    if buf_len(fallback) > 0 then
                        face_load_free(font_worker_load_fallback_file(w | f, buf_cstr(fallback)))
                    else
                        ()
            in
                workspace_worker_text_start(w | f)
            end

implement workspace_worker_font(w | primary, fallback) = let
    val f = font_open()
    val start = worker_started(w | f, primary, fallback)
in
    if engine_ready(start) then
        Some_vt(f)
    else let
        (* what was found wrong in its faces, before it goes *)
        val () = font_work_publish(f)
        val () = font_free(f)
    in
        None_vt()
    end
end
