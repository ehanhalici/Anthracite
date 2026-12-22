(* A typed position column of n entries whose entries are written before they are read (a stack,
   a collected order, the active scalars). It is made with mem_array_make_elt and the witness 0,
   which exists when n > 0; n = 0 is the empty column. (mem_array_make_range would also fill it,
   but through the prelude's range loop, whose additions are not proven.) Include after
   staload "mem.sats" and #include "mem_array.hats". *)
#ifndef ANTHRACITE_BIDI_COLUMN_HATS
#define ANTHRACITE_BIDI_COLUMN_HATS

fn bidi_ix_column{n:nat | n <= SZ_MAX}(n: int(n)):<1> arrayptr(Ix(n), n) =
    if n > 0 then
        mem_array_make_elt<Ix(n)>(i2sz(n), 0)
    else
        mem_array_make_list_vt<Ix(n)>(n, list_vt_nil())

#endif
