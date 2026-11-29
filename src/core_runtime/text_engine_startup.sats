staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "data_font/resources/font.sats"
staload "data_font/native/text/native_text_assets_types.sats"

(* The text data and fallback face paths: the environment's (read through the door), else the
   build's. A worker thread reads them under its own capability. *)
fun workspace_text_location(pf: !Ingress | (*none*) ): NativeAssetLocation
fun workspace_text_location_worker(w: !WorkerIngress | (*none*) ): NativeAssetLocation
fun workspace_arabic_font_path(pf: !Ingress | (*none*) ): string
(* The primary face: ANTHRACITE_PRIMARY_FONT, else ANTHRACITE_FONT (as the shell read them,
   "" when not set), else the build's embedded default. *)
fun workspace_primary_font_path(primary: string, font: string): string
fun workspace_symbol_font_path(pf: !Ingress | (*none*) ): string
fun workspace_emoji_font_path(pf: !Ingress | (*none*) ): string
fun workspace_symbol_font_path_worker(w: !WorkerIngress | (*none*) ): string
fun workspace_emoji_font_path_worker(w: !WorkerIngress | (*none*) ): string
fun workspace_arabic_font_start(pf: !Ingress | f: !Font): bool
fun workspace_symbol_font_start(pf: !Ingress | f: !Font): void
fun workspace_emoji_font_start(pf: !Ingress | f: !Font): void
(* Loads the primary face (the environment's, the embedded default, fontconfig's system face
   as the last resort), a fallback face from fontconfig when the face brought none, the
   Arabic, symbol and emoji faces, and starts the text engine. The environment and
   fontconfig are read here, through ingress. *)
fun workspace_font_start(pf: !Ingress | f: !Font): bool
(* A Font without a fallback face takes fontconfig's face for Arabic text (as a face load
   did before phase 4); a face that cannot be loaded is reported. *)
fun workspace_system_fallback(pf: !Ingress | f: !Font): void
(* Loads a primary face file and, when it brought no fallback face, fontconfig's. *)
fun workspace_use_font_file(pf: !Ingress | f: !Font, path: string): bool
(* Unicode assets for a Font whose faces are already loaded, without status
   lines: worker threads must not interleave output with the main thread. *)
fun workspace_worker_text_start(w: !WorkerIngress | f: !Font): bool
(* A worker's Font from the main Font's face files (primary, then fallback when there is
   one), with the symbol and emoji faces and the Unicode assets: None when it cannot shape. *)
fun workspace_worker_font(w: !WorkerIngress | primary: !Buf, fallback: !Buf): Option_vt(Font)
