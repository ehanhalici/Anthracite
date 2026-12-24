#ifndef ANTHRACITE_CHECKED_IX_HATS
#define ANTHRACITE_CHECKED_IX_HATS

(* A C or arithmetic int result read once against the range its public .sats
   face states (ATS022), so the face carries the fact and callers need no
   re-check: int_word reads it where it is answered, the gate of its site tests the range.
   A value outside the range is a broken producer: the raw owners log it (int_range_rejected,
   os/answers.sats), the pure core reports it (foundation/work_tally.sats), and the nearest value
   inside the range (the end the producer's contract names) is returned, never silently. *)

(* The one reader of an int no type knows (what a C call answers): a C int is a 32-bit int
   (tools/lint/tcb.toml, c_int_is_32_bits) and nothing more is claimed. *)
fn int_word(x: int):<> I32 = int_of_llint(llint_of_any_int(x))

#endif
