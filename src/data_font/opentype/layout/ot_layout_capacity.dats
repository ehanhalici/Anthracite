#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/layout/ot_layout_work.sats"

(* A negative count, or one the budget left does not cover, charges nothing. *)
implement ot_layout_charge(remaining, count) = let
    val left = remaining
in
    if count < 0 then
        false
    else if left < count then
        false
    else let
        val () = remaining := left - count
    in
        true
    end
end
