staload "mem.sats"

(* A new directory of its own; the caller retains its path until its users finish. *)
fun selftest_fixture_open(root: &Buf >> Buf):<1> bool
