#include "data_font/native/ownership/font_native_slot_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/saturating.hats"

(* The generation is an epoch counter compared only for equality with the token a run was shaped under; it
   advances modulo 2^31. A token aliases a current generation only after 2^31 font replacements while that
   one run is still held, which no run survives (a run lives within one measured or drawn line). *)
implement font_native_generation_next(value) =
    if ige(value, SIGNED_INT_MAX_VALUE) then
        0
    else
        saturating_sum(value, 1)

implement font_native_cache_release(slot) =
    case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(cache) => native_shape_cache_dispose(cache)

implement font_native_cache_reset(slot) = let
    val old = slot
    val () = slot := None_vt()
in
    font_native_cache_release(old)
end
