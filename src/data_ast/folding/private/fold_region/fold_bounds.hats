(* The sizes the fold scan proves its counters against, and the one log line of
   a size the tables do not hold. Shared by the owner and the white-box tests
   that include a single group (the guard keeps one copy per unit). *)
#ifndef ANTHRACITE_FOLD_BOUNDS_HATS
#define ANTHRACITE_FOLD_BOUNDS_HATS

staload "foundation/arith.sats"
staload "data_ast/folding/fold_region.sats"

(* A visual indent counts at most 4 columns per byte, so 4 * FOLD_TEXT_MAX must
   fit an int; a document past it or past SZ_MAX lines is rejected once at the
   build (no folds). *)
stadef FOLD_TEXT_MAX = 536870911

macdef FOLD_TEXT_MAX_VALUE = 536870911

stadef HEADING_MAX = 6
(* The most records a table holds: 16 * FR_RECORDS_MAX bytes stay a size
   (SZ_MAX), so every record offset is proven to fit. *)
stadef FR_RECORDS_MAX = 67108863

macdef FR_RECORDS_MAX_VALUE = 67108863
(* FR_ENTRY_BYTES of fold_region.sats, multiplied here: a macro of the face
   expands with the face's (prelude, checked) operators. *)
macdef FR_RECORD_BYTES = FR_ENTRY_WORDS * BYTES_PER_WORD

(* The scan keeps what it has and goes on; event names the table, key=value the
   rejected size. *)
fun fold_rejected(event: string, reason: string, key: string, value: int):<1> void =
    println!("event=", event, " status=rejected reason=", reason, " ", key, "=", value)

#endif
