#include "share/atspre_staload.hats"
staload "data_font/opentype/tables/opentype_types.sats"

(* A span of fewer than no bytes cannot be written. *)
fun wrong_length{l:neg}(length: int(l)): OtSpan = @{offset = 8, length = length}
