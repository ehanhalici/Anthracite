(* Negative type test (mem_array_leak_type_error): a typed array is linear, so a function
   that makes one and never releases it (mem_array_free) does not type-check; the bytes it
   charged to mem_live could never be refunded. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
#include "mem_array.hats"

fn rejected_leak(): void = let
    val rows = mem_array_make_elt<int>(i2sz(4), 0)
in
end
