(* The bits two bytes have together: a set of modifiers is a byte. *)
#ifndef ANTHRACITE_WIN_BYTE_BITS_HATS
#define ANTHRACITE_WIN_BYTE_BITS_HATS

staload "mem.sats"

fn byte_or(a: ByteValue, b: ByteValue):<> ByteValue =
    byte_nat(byte_of_uint(g0uint_lor(u_of(a), u_of(b))))

fn byte_and(a: ByteValue, b: ByteValue):<> ByteValue =
    byte_nat(byte_of_uint(g0uint_land(u_of(a), u_of(b))))

(* The bits of a that b does not have. *)
fn byte_without(a: ByteValue, b: ByteValue):<> ByteValue = byte_and(a, 255 - b)

#endif
