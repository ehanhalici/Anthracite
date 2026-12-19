(* A code point or scalar that is a plain int on a public face, read once against 0 <= x: a
   negative one is logged under the site name (event=int_range) and read as 0. The int is typed
   as a 32-bit int first (every dynamic int is one). *)
#ifndef ANTHRACITE_TEXT_NAT_HATS
#define ANTHRACITE_TEXT_NAT_HATS

staload "airlock.sats"
#include "foundation/checked_ix.hats"

fn text_nat_of(site: string, x: int):<1> [r:nat] int(r) = let
    val i = int_of_llint(llint_of_any_int(x))
in
    if i >= 0 then
        i
    else let
        val () = int_range_rejected(site, x)
    in
        0
    end
end

#endif
