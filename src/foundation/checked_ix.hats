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

(* ~1 <= x (the failure sentinel ~1 or a natural count). The sentinel is the proven negation
   arith_neg(1) (airlock.sats), so this header adds no checked arithmetic to a unit that is
   not strict (foundation/arith_strict.hats). *)
fn checked_or_neg1(site: string, x: int):<1> [r:int | r >= ~1] int(r) = let
    val i = int_of_llint(llint_of_any_int(x))
in
    if i >= arith_neg(1) then
        i
    else let
        val () = int_range_rejected(site, x)
    in
        arith_neg(1)
    end
end

#endif
