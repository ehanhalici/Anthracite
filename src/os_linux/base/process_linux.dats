(* os/process.sats: what Linux tells of a process in /proc. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/process.sats"
staload "os_linux/base/process_c.sats"
#include "foundation/checked_ix.hats"

implement argument_count() = let
    val n = int_word(os_argc())
in
    if n >= 0 then n else 0
end

implement argument_at(i) = os_argv(i)

implement resident_kb() = let
    val k = int_word(os_rss_kb())
in
    if k >= 0 then k else ~1
end
