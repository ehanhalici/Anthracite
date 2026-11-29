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
fun activated(result: FontTextEnable): bool =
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

fun pool_started(f: !Font): bool = let
    (* The worker pool is created once here and lives until the process exits. *)
    val workers = workers_ensure()
    val () = println!("event=worker_pool workers=", workers, " chunk_bytes=", workers_chunk_bytes())
in
    font_text_active(f)
end

fun engine_started(pf: !Ingress | f: !Font, trace: bool): bool =
    if workspace_arabic_font_start(pf | f) then let
        val () = workspace_symbol_font_start(pf | f)
        val () = workspace_emoji_font_start(pf | f)
    in
        (
            if activated(font_text_start(pf | f, workspace_text_location(pf | ), trace)) then
                pool_started(f)
            else
                false
        )
    end else
        false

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

(* fontconfig's monospace face: the last resort when no other primary face loads. *)
fun system_primary(pf: !Ingress | f: !Font): bool =
    case+ ingress_font_path(pf | FontQueryMono()) of
    | ~FontPathNone() => false
    | ~FontPathFound(path) => let
            val loaded = workspace_use_font_file(pf | f, buf_cstr(path))
        in
            buf_free(path);
            loaded
        end

implement workspace_font_start(pf | f) = let
    (* An unset variable is the embedded default; an empty one is rejected (logged). *)
    val sources: FontDefaultSources = @{
        font = ingress_env_path(pf | "ANTHRACITE_FONT", "font_embedded_default"),
        primary = ingress_env_path(pf | "ANTHRACITE_PRIMARY_FONT", "font_embedded_default")
    }
    (* why: the sort is the application's concern; it also logs rejected fields *)
    val @(_, run) = config_load_choices(pf | false)
    val trace = ingress_env_switch(
        pf | "ANTHRACITE_TRACE_METRIC_MISSES",
        opt_on(run, OptTraceMetrics),
        "trace_metric_misses_off"
    )
    val path = workspace_primary_font_path(sources.primary, sources.font)
    val loaded =
        workspace_use_font_file(pf | f, path)
            orelse (font_load_default(pf | f, sources)
                andalso let
                    val () = workspace_system_fallback(pf | f)
                in
                    true
                end)
            orelse system_primary(pf | f)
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

fun enabled_quietly(result: FontTextEnable): void =
    case+ result of
    | ~FontTextEnabled() => ()
    | ~FontTextAlreadyEnabled() => ()
    | ~FontTextAssetsFailed(error) => ()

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
    val () = enabled_quietly(font_worker_text_start(w | f, workspace_text_location_worker(w | )))
in
    font_text_active(f)
end

implement workspace_worker_font(w | primary, fallback) = let
    val f = font_open()
    val loaded = igt(buf_len(primary), 0) andalso font_worker_load_file(w | f, buf_cstr(primary))
    val () =
        if loaded andalso igt(buf_len(fallback), 0) then (
            if font_worker_load_fallback_file(w | f, buf_cstr(fallback)) then
                ()
            else
                ()
        ) else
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
