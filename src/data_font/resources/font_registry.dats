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

(* Registry ids count font loads from 1; the counter wraps back to 1 after 2^31-1 loads,
   as every generation counter does (ids are only compared between live fonts). *)
(* The stored counter starts at 0 and only ever holds ids this function returned, so it is never
   negative; a negative value is rejected visibly and numbering restarts at 1. *)
fn next_id(current: int):<1> [n:pos] int(n) = let
    val c = int_of_llint(llint_of_any_int(current))
in
    if c >= SIGNED_INT_MAX_VALUE then
        1
    else if c >= 0 then
        c + 1
    else let
        val () = println!("event=font_registry_next status=rejected reason=negative_counter")
    in
        1
    end
end

implement font_registry_next() = let
    val value = next_id(font_registry_load())
    val () = font_registry_store(value)
in
    value
end

implement font_registry_id(f) = f_registry(f)
