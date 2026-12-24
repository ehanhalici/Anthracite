#ifndef ANTHRACITE_INGRESS_DOOR_HATS
#define ANTHRACITE_INGRESS_DOOR_HATS

(* What the files of src/ingress share. The includer is strict (foundation/arith_strict.hats)
   and has staloaded mem.sats, airlock.sats and foundation/arith.sats. A size, a count, a descriptor
   or a character the system or a library answered is read with int_word, once, where it enters typed
   code, and the caller tests the range it needs; nothing below tests it again. *)
#include "foundation/checked_ix.hats"
#include "foundation/child_path.hats"

#endif
