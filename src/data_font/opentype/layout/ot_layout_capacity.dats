#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/layout/ot_layout_work.sats"

(* The counter and the count are the plain numbers of the validators outside this directory, so the
   subtraction stays the checked one of common.hats; the test above it keeps it from underflowing. *)
implement ot_layout_charge(remaining, count) =
    if ilt(count, 0) orelse ilt(remaining, count) then
        false
    else let
        val () = remaining := isub(remaining, count)
    in
        true
    end
