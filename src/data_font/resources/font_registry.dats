#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/resources/font_registry.sats"
staload "foundation/work_tally.sats"

(* Registry ids count font loads from 1; the counter wraps back to 1 after 2^31-1 loads,
   as every generation counter does (ids are only compared between live fonts). *)
(* The stored counter starts at 0 and only ever holds ids this function returned, so it is never
   negative; a negative value is answered as RegistryRestarted and numbering restarts at 1. *)
fn next_id():<1> RegistryTaken = let
    val c = int_of_llint(llint_of_any_int(font_registry_load()))
in
    if c >= SIGNED_INT_MAX_VALUE then
        @{id = 1, counter = RegistryCounts()}
    else if c >= 0 then
        @{id = c + 1, counter = RegistryCounts()}
    else
        @{id = 1, counter = RegistryRestarted()}
end

implement font_registry_next() = let
    val taken = next_id()
    val () = font_registry_store(taken.id)
in
    taken
end

implement font_registry_take(f) = let
    val taken = font_registry_next()
    val () =
        case+ taken.counter of
        | RegistryCounts() => ()
        | RegistryRestarted() => font_report(f, ReportFont(ReportRegistryCounter()))
in
    taken.id
end

implement font_registry_id(f) = f_registry(f)
