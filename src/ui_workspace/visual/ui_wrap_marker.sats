staload "core_render/render.sats"

(* The soft-wrap arrow drawn at a wrapped row's end. Editor decoration, not
   document text: it must not depend on a font's cmap. *)
fun ui_wrap_marker(r: !Rend, x: int, y: int, color: uint): void
