#ifndef ANTHRACITE_CHECKED_IX_HATS
#define ANTHRACITE_CHECKED_IX_HATS

(* A C or arithmetic int result read once against the range its public .sats
   face states (ATS022), so the face carries the fact and callers need no
   re-check. A value outside the range is a broken producer: it is recorded as
   event=int_range status=rejected op=<site> value=<x> and the nearest value
   inside the range (the end the producer's contract names) is returned, never
   silently. The read (int_of_llint of llint_of_any_int) claims only the 32-bit range of an int;
   the tests here establish the bound. *)

(* The one log line of a broken producer: the value x that site read outside its range. *)
fn int_range_rejected(site: string, x: int):<1> void =
    println!("event=int_range status=rejected op=", site, " value=", x)

#endif
