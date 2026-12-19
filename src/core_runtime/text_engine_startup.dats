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
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "config/conf.sats"
staload "core_runtime/config_io.sats"
staload "mem.sats"

(* A failed start is a value: the caller (application) ends the session
   instead of the process aborting here. *)
fn activated(result: FontTextEnable):<1> bool =
    case+ result of
    | ~FontTextEnabled() => let
            val () = println!(
                "event=text_engine engine=native unicode=18.0.0 layout=shared_span document_rows=projected_pixel wrap=shared_body height=shared_body caret=shared_body status=ready"
            )
        in
            true
        end
    | ~FontTextAlreadyEnabled() => let
            val () = println!("event=text_engine engine=native status=already_ready")
        in
            true
        end
    | ~FontTextAssetsFailed(error) => let
            val () = println!(
                "event=text_engine engine=native status=failed reason=unicode_assets detail=",
                error.detail
            )
        in
            false
        end

fn pool_started(f: !Font):<1> bool = let
    (* The worker pool is created once here and lives until the process exits. *)
    val workers = workers_ensure()
    val () = println!("event=worker_pool workers=", workers, " chunk_bytes=", workers_chunk_bytes())
in
    font_text_active(f)
end

fn engine_started(pf: !Ingress | f: !Font, trace: bool):<1> bool =
    if not(workspace_arabic_font_start(pf | f)) then
        false
    else let
        val () = workspace_symbol_font_start(pf | f)
        val () = workspace_emoji_font_start(pf | f)
    in
        (
            if activated(font_text_start(pf | f, workspace_text_location(pf | ), trace)) then
                pool_started(f)
            else
                false
        )
    end

implement workspace_system_fallback(pf | f) =
    if font_has_fallback(f) then
        ()
    else
        case+ ingress_font_path(pf | FontQueryArabic()) of
        | ~FontPathNone() => ()
        | ~FontPathFound(path) => let
                val () =
                    if font_load_fallback_file(pf | f, buf_cstr(path)) then
                        ()
                    else
                        println!("event=font_fallback status=unavailable")
            in
                buf_free(path)
            end

implement workspace_use_font_file(pf | f, path) =
    if font_load_file(pf | f, path) then let
        val () = workspace_system_fallback(pf | f)
    in
        true
    end else
        false

(* The embedded default face (with its style faces), and fontconfig's Arabic face when it
   brought no fallback face. *)
fn default_primary(pf: !Ingress | f: !Font):<1> bool =
    if font_load_default(pf | f) then let
        val () = workspace_system_fallback(pf | f)
    in
        true
    end else
        false

(* fontconfig's monospace face: the last resort when the embedded face does not load. *)
fn system_primary(pf: !Ingress | f: !Font):<1> bool =
    case+ ingress_font_path(pf | FontQueryMono()) of
    | ~FontPathNone() => false
    | ~FontPathFound(path) => let
            val loaded = workspace_use_font_file(pf | f, buf_cstr(path))
        in
            buf_free(path);
            loaded
        end

implement workspace_font_start(pf | f) = let
    (* why: the sort is the application's concern; it also logs rejected fields *)
    val @(_, run) = config_load_choices_quiet(pf | )
    val trace = ingress_env_switch(
        pf | "ANTHRACITE_TRACE_METRIC_MISSES",
        opt_on(run, OptTraceMetrics),
        "trace_metric_misses_off"
    )
    (* The face is not a setting: the embedded IBM Plex Mono, fontconfig's only if it fails. *)
    val loaded = default_primary(pf | f) orelse system_primary(pf | f)
in
    (* The embedded default face always loads; without any face there is no
     text engine to run the editor on (the bitmap fallback is gone). *)
    if not(loaded) then let
        val () = println!("event=text_engine engine=native status=failed reason=primary_font")
    in
        false
    end else
        engine_started(pf | f, trace)
end

(* Whether the worker's text engine is there after its start. The failure is logged once, by the
   main thread's own start (activated); the worker stays quiet and runs without the engine. *)
datatype WorkerText =
    | WorkerTextReady
    | WorkerTextAbsent

fn worker_text_of(result: FontTextEnable):<> WorkerText =
    case+ result of
    | ~FontTextEnabled() => WorkerTextReady()
    | ~FontTextAlreadyEnabled() => WorkerTextReady()
    | ~FontTextAssetsFailed(error) => WorkerTextAbsent()

implement workspace_worker_text_start(w | f) = let
    val () =
        if font_worker_load_symbol_file(w | f, workspace_symbol_font_path_worker(w | )) then
            ()
        else
            ()
    val () =
        if font_worker_load_emoji_file(w | f, workspace_emoji_font_path_worker(w | )) then
            ()
        else
            ()
    val text = worker_text_of(font_worker_text_start(w | f, workspace_text_location_worker(w | )))
in
    case+ text of
    | WorkerTextReady() => font_text_active(f)
    | WorkerTextAbsent() => false
end

implement workspace_worker_font(w | primary, fallback) = let
    val f = font_open()
    val loaded = igt(buf_len(primary), 0) andalso font_worker_load_file(w | f, buf_cstr(primary))
    val () =
        if not(loaded andalso igt(buf_len(fallback), 0)) then
            ()
        else if font_worker_load_fallback_file(w | f, buf_cstr(fallback)) then
            ()
        else
            ()
    val ready = loaded andalso workspace_worker_text_start(w | f)
in
    if ready then
        Some_vt(f)
    else let
        val () = font_free(f)
    in
        None_vt()
    end
end
