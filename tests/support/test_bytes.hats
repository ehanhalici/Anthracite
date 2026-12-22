#ifndef ANTHRACITE_TEST_BYTES_HATS
#define ANTHRACITE_TEST_BYTES_HATS

staload "mem.sats"

(* A plain test number as the byte a buffer keeps of it: its low eight bits. *)
fn test_byte(value: int):<> ByteValue = byte_nat(byte_of_int(value))

#endif
