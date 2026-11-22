#include "data_font/native/text/native_text_analysis_internal.hats"
staload "airlock.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/native/text/native_text_items_types.sats"
staload "data_font/native/text/native_text_items.sats"
staload "data_font/native/text/native_text_items_work.sats"
(* Invariant: item finish strictly advances (text analysis, not font data); the measure is the scalar count. *)
fun native_items_fuel_failed(): int = anth_die_int()
fun native_items_walk_failed(): void = anth_die_void()
