staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "data_font/resources/font.sats"
staload "data_font/native/text/native_text_assets_types.sats"
fun workspace_text_location(): NativeAssetLocation
fun workspace_arabic_font_path(): string
(* The primary face: ANTHRACITE_PRIMARY_FONT, else ANTHRACITE_FONT (as the shell read them,
   "" when not set), else the build's embedded default. *)
fun workspace_primary_font_path(primary: string,font: string): string
fun workspace_symbol_font_path(): string
fun workspace_emoji_font_path(): string
fun workspace_arabic_font_start(f: !Font): bool
fun workspace_symbol_font_start(f: !Font): void
fun workspace_emoji_font_start(f: !Font): void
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
fun workspace_worker_text_start(f: !Font): bool
