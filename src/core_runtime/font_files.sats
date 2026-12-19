(* The shell side of the font's requests (data_font font_face_need_primary and
   font_face_need_fallback, native_text_assets_needs):
   face files and the Unicode asset files are read through the door, on the main thread under
   the shell's capability, on a worker thread under the thread's own. *)
staload "mem.sats"
staload "ingress/ingress.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"

fun font_load_file(pf: !Ingress | f: !Font, path: string):<1> bool
fun font_load_fallback_file(pf: !Ingress | f: !Font, path: string):<1> bool
fun font_load_symbol_file(pf: !Ingress | f: !Font, path: string):<1> bool
fun font_load_emoji_file(pf: !Ingress | f: !Font, path: string):<1> bool
(* The embedded default face and its style faces (font_load_embedded_default), logged as the
   other faces are; a style face that did not load is logged too. A worker's Font (the shell's
   font_worker_load_file of the primary path) has no style faces: workers shape and wrap, which
   read the regular face only, and never draw. *)
fun font_load_default(pf: !Ingress | f: !Font):<1> bool
(* The text engine with the asset files at location (nothing is read when it is already on). *)
fun font_text_start(
    pf: !Ingress | f: !Font,
    location: NativeAssetLocation,
    trace: bool
):<1> FontTextEnable
fun font_worker_load_file(w: !WorkerIngress | f: !Font, path: string):<1> bool
fun font_worker_load_fallback_file(w: !WorkerIngress | f: !Font, path: string):<1> bool
fun font_worker_load_symbol_file(w: !WorkerIngress | f: !Font, path: string):<1> bool
fun font_worker_load_emoji_file(w: !WorkerIngress | f: !Font, path: string):<1> bool
fun font_worker_text_start(
    w: !WorkerIngress | f: !Font,
    location: NativeAssetLocation
):<1> FontTextEnable
