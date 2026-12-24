(* os/counters.sats: Windows lets no program read the counters of its processors without a driver. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "os/counters.sats"

implement counter_open(event) = ~1

implement counter_start(counter) = ()

implement counter_stop(counter) = ()

implement counter_value(counter) = 0LL
