(* The font's face and asset files are read by the shell (core_runtime/font_files.sats): a
   harness opens its own capability for each load (tests may; in the program only
   src/main.dats opens one). Needs data_font/resources/font.sats staloaded by the includer. *)
staload "effect/need.sats"
staload "data_font/resources/font.sats"
staload "ingress/ingress.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "core_runtime/font_files.sats"

(* Whether the face is there: all a harness asks (why it is not is logged). *)
fun face_took(load: FaceLoad): bool =
    case+ load of
    | ~FaceLoaded() => true
    | ~FaceLoadFailed(_) => false

fun font_use_file(f: !Font, path: string): bool = let
    val (pf | ()) = ingress_open()
    val r = face_took(font_load_file(pf | f, path))
    prval () = ingress_close(pf)
in
    r
end

fun font_use_fallback_file(f: !Font, path: string): bool = let
    val (pf | ()) = ingress_open()
    val r = face_took(font_load_fallback_file(pf | f, path))
    prval () = ingress_close(pf)
in
    r
end

fun font_use_symbol_file(f: !Font, path: string): bool = let
    val (pf | ()) = ingress_open()
    val r = face_took(font_load_symbol_file(pf | f, path))
    prval () = ingress_close(pf)
in
    r
end

fun font_use_emoji_file(f: !Font, path: string): bool = let
    val (pf | ()) = ingress_open()
    val r = face_took(font_load_emoji_file(pf | f, path))
    prval () = ingress_close(pf)
in
    r
end

fun font_text_enable(f: !Font, location: NativeAssetLocation): FontTextEnable = let
    val (pf | ()) = ingress_open()
    val r = font_text_start(pf | f, location, false)
    prval () = ingress_close(pf)
in
    r
end
