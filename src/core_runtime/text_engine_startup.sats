staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "data_font/resources/font.sats"
staload "core_runtime/font_files.sats"
staload "data_font/native/text/native_text_assets_types.sats"

(* The text data and fallback face paths: the environment's (read through the door), else the
   build's. A worker thread reads them under its own capability. *)
fun workspace_text_location(pf: !Ingress | (*none*) ):<1> NativeAssetLocation
fun workspace_text_location_worker(w: !WorkerIngress | (*none*) ):<1> NativeAssetLocation
fun workspace_arabic_font_path(pf: !Ingress | (*none*) ):<1> string
fun workspace_symbol_font_path(pf: !Ingress | (*none*) ):<1> string
fun workspace_emoji_font_path(pf: !Ingress | (*none*) ):<1> string
fun workspace_symbol_font_path_worker(w: !WorkerIngress | (*none*) ):<1> string
fun workspace_emoji_font_path_worker(w: !WorkerIngress | (*none*) ):<1> string
fun workspace_arabic_font_start(pf: !Ingress | f: !Font):<1> FaceLoad
fun workspace_symbol_font_start(pf: !Ingress | f: !Font):<1> void
fun workspace_emoji_font_start(pf: !Ingress | f: !Font):<1> void

(* How the start of a Font's text engine ended: ready, or the step it stopped at (its log line is
   printed there). EngineInactive: the assets were taken and the Font still says it is off. *)
datatype EngineStart =
    | EngineReady
    | EngineNoPrimaryFace
    | EngineNoArabicFace
    | EngineNoAssets
    | EngineInactive

(* Loads the primary face (the embedded default with its style faces, fontconfig's system face
   as the last resort), a fallback face from fontconfig when the face brought none, the
   Arabic, symbol and emoji faces, and starts the text engine. The environment and
   fontconfig are read here, through ingress. *)
fun workspace_font_start(pf: !Ingress | f: !Font):<1> EngineStart
fun engine_ready(start: EngineStart):<> bool
(* A Font without a fallback face takes fontconfig's face for Arabic text (as a face load
   did before phase 4); a face that cannot be loaded is reported. *)
fun workspace_system_fallback(pf: !Ingress | f: !Font):<1> void
(* Loads a primary face file and, when it brought no fallback face, fontconfig's. *)
fun workspace_use_font_file(pf: !Ingress | f: !Font, path: string):<1> FaceLoad
(* Unicode assets for a Font whose faces are already loaded, without status
   lines: worker threads must not interleave output with the main thread. *)
fun workspace_worker_text_start(w: !WorkerIngress | f: !Font):<1> EngineStart
(* A worker's Font from the main Font's face files (primary, then fallback when there is
   one), with the symbol and emoji faces and the Unicode assets: None when it cannot shape. *)
fun workspace_worker_font(w: !WorkerIngress | primary: !Buf, fallback: !Buf):<1> Option_vt(Font)
