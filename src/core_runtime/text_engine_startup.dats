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
(* A failed start is a value: the caller (application) ends the session
   instead of the process aborting here. *)
fun activated(result: FontTextEnable): bool = case+ result of
  | ~FontTextEnabled() => let
    val ()=println!("event=text_engine engine=native unicode=18.0.0 layout=shared_span document_rows=projected_pixel wrap=shared_body height=shared_body caret=shared_body status=ready")
  in true end
  | ~FontTextAlreadyEnabled() => let
    val ()=println!("event=text_engine engine=native status=already_ready")
  in true end
  | ~FontTextAssetsFailed(error) => let
    val ()=println!("event=text_engine engine=native status=failed reason=unicode_assets detail=",error.detail)
  in false end
fun pool_started(f: !Font): bool = let
  (* The worker pool is created once here and lives until the process exits. *)
  val workers=workers_ensure()
  val ()=println!("event=worker_pool workers=",workers," chunk_bytes=",workers_chunk_bytes())
in font_text_active(f) end
fun engine_started(f: !Font): bool =
  if workspace_arabic_font_start(f) then let
    val ()=workspace_symbol_font_start(f)
    val ()=workspace_emoji_font_start(f)
  in (
    if activated(font_text_enable(f,workspace_text_location())) then pool_started(f) else false
  ) end else false
implement workspace_font_start(f) = let
  val path = workspace_primary_font_path()
  val loaded = font_use_file(f, path) orelse font_load_default(f)
in
  (* The embedded default face always loads; without any face there is no
     text engine to run the editor on (the bitmap fallback is gone). *)
  if not(loaded) then let
    val ()=println!("event=text_engine engine=native status=failed reason=primary_font")
  in false end else engine_started(f)
end

fun enabled_quietly(result: FontTextEnable): void = case+ result of
  | ~FontTextEnabled() => () | ~FontTextAlreadyEnabled() => () | ~FontTextAssetsFailed(error) => ()
implement workspace_worker_text_start(f) = let
  val ()=if font_use_symbol_file(f,workspace_symbol_font_path()) then () else ()
  val ()=if font_use_emoji_file(f,workspace_emoji_font_path()) then () else ()
  val ()=enabled_quietly(font_text_enable(f,workspace_text_location()))
in font_text_active(f) end
