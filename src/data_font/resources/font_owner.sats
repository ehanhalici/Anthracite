staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/native/ownership/font_native_types.sats"

(* The registry identity and generation of one face slot, read from the Font owner. *)
fun font_native_current(f: !Font, face: FontGlyphFace):<!ntm> FontNativeToken
