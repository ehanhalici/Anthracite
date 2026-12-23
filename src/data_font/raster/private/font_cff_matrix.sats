(* Private capability contract: the FontMatrix of a CFF glyph over its decoded outline. *)
staload "foundation/arith.sats"
staload "data_font/resources/font.sats"
staload "data_font/raster/font_gray.sats"

(* The decoded points of glyph gid (whole font units) taken to the size as cff_slot_load does: by
   the glyph's FontMatrix and its offset (the top dictionary's, in a CID face joined with the one
   of the glyph's font dictionary), then by the scale, which a font dictionary of another unit
   corrects. The advance is the hmtx one through the same matrix. A matrix no glyph can be placed
   by is refused (cff_outline_refused). *)
fun cff_place_glyph{g:nat}(f: !Font, gid: int(g), scale: FtScale):<1> Advance26
