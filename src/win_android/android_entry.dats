(* The two functions Java calls (android/java, Native). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "program.sats"
staload "win_android/android_link.sats"
staload "win_android/window_c.sats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"

implement java_run(env, class) = program_run_bare()

implement java_give(env, class, surfaces, surface) =
    if window_give(env, int_word(surfaces), surface) then
        1
    else
        0
