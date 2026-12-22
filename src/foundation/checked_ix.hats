#ifndef ANTHRACITE_CHECKED_IX_HATS
#define ANTHRACITE_CHECKED_IX_HATS

(* A C or arithmetic int result read once against the range its public .sats
   face states (ATS022), so the face carries the fact and callers need no
   re-check: int_word reads it where it is answered, the gate of its site tests the range.
   A value outside the range is a broken producer: it is recorded as
   event=int_range status=rejected op=<site> value=<x> and the nearest value
   inside the range (the end the producer's contract names) is returned, never
   silently. *)

(* The one reader of an int no type knows (what a C call answers): a C int is a 32-bit int
   (tools/lint/tcb.toml, c_int_is_32_bits) and nothing more is claimed. *)
fn int_word(x: int):<> I32 = int_of_llint(llint_of_any_int(x))

(* The one log line of a broken producer: the value v that site read outside its range lo .. hi. *)
fn int_range_rejected{lo,hi:int}{v:int | v < lo || v > hi}(site: string, v: int(v)):<1> void =
    println!("event=int_range status=rejected op=", site, " value=", v)

#endif
