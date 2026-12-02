#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

(* The one sum no type bounds: the row total of the sets before it has no static limit (the work
   budget that limits it is a run-time test of the cache owner), so the sum is the checked one; its
   result is the exact total, a natural, for every caller that returns. *)
implement gpos_pair_total_next(total, count) = total + 2 * count
