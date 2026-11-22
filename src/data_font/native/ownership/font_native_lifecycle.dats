#include "data_font/native/ownership/font_native_slot_internal.hats"
(* Invariant: the generation counter needs 2^31 resets to overflow; saturating would alias cache generations. *)
fun generation_exhausted(): int = anth_die_int()
implement font_native_generation_next(value) = if ige(value,SIGNED_INT_MAX_VALUE) then generation_exhausted() else iadd(value,1)
implement font_native_cache_release(slot) = case+ slot of
  | ~None_vt() => () | ~Some_vt(cache) => native_shape_cache_dispose(cache)
implement font_native_cache_reset(slot) = let val old=slot val ()=slot := None_vt()
in font_native_cache_release(old) end
