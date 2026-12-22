#include "share/atspre_staload.hats"
staload "data_font/opentype/tables/opentype_types.sats"

(* A span that starts before the image cannot be written. *)
fun wrong_offset{o:neg}(offset: int(o)): OtSpan = @{offset = offset, length = 8}
