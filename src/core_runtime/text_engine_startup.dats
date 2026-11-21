#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_runtime/workers.sats"
fun startup_failed(): void = anth_die_void()
fun activated(result: FontTextEnable): void = case+ result of
  | ~FontTextEnabled() =>
    println!("event=text_engine engine=native unicode=18.0.0 layout=shared_span document_rows=projected_pixel wrap=shared_body height=shared_body caret=shared_body status=ready")
  | ~FontTextAlreadyEnabled() => println!("event=text_engine engine=native status=already_ready")
  | ~FontTextAssetsFailed(error) => let
    val ()=println!("event=text_engine engine=native status=failed reason=unicode_assets detail=",error.detail)
  in startup_failed() end
implement workspace_font_start(f) = let
  val path = workspace_primary_font_path()
  val loaded = font_use_file(f, path) orelse font_load_default(f)
in
  (* The embedded default face always loads; without any face there is no
     text engine to run the editor on (the bitmap fallback is gone). *)
  if not(loaded) then let
    val ()=println!("event=text_engine engine=native status=failed reason=primary_font")
    val ()=startup_failed()
  in false end else let
    val ()=workspace_arabic_font_start(f)
    val ()=activated(font_text_enable(f,workspace_text_location()))
    (* The worker pool is created once here and lives until the process exits. *)
    val workers=workers_ensure()
    val ()=println!("event=worker_pool workers=",workers," chunk_bytes=",workers_chunk_bytes())
  in font_text_active(f) end
end

fun enabled_quietly(result: FontTextEnable): void = case+ result of
  | ~FontTextEnabled() => () | ~FontTextAlreadyEnabled() => () | ~FontTextAssetsFailed(error) => ()
implement workspace_worker_text_start(f) = let
  val ()=enabled_quietly(font_text_enable(f,workspace_text_location()))
in font_text_active(f) end
