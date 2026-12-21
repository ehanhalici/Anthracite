(* The sizes the fold scan proves its counters against. Shared by the owner and the white-box
   tests that include a single group (the guard keeps one copy per unit). *)
#ifndef ANTHRACITE_FOLD_BOUNDS_HATS
#define ANTHRACITE_FOLD_BOUNDS_HATS

staload "foundation/arith.sats"
staload "data_ast/folding/fold_region.sats"

(* A visual indent counts at most 4 columns per byte, so 4 * FOLD_TEXT_MAX must
   fit an int; a document past it is rejected once at the build (no folds). *)
stadef FOLD_TEXT_MAX = 536870911

macdef FOLD_TEXT_MAX_VALUE = 536870911

stadef HEADING_MAX = 6

#endif
