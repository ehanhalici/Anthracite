(* Proven operators on document coordinates for one file: after this include, + - * / % on an
   indexed llint are the 64-bit operations of airlock.sats (each call proves that its result fits
   a signed 64-bit llint, a divisor that it is positive). An unindexed llint keeps the prelude's
   checked operators. *)
#ifndef ANTHRACITE_DOC_PIXEL_OPS_HATS
#define ANTHRACITE_DOC_PIXEL_OPS_HATS

staload "airlock.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"

overload +with llint_add of 30
overload -with llint_sub of 30
overload * with llint_mul of 30
overload / with llint_ndiv of 30
overload % with llint_nmod of 30

#endif
