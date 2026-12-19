staload "mem.sats"

(* Caller retains the root and each joined path until its users finish. *)
fun selftest_fixture_open(root: &Buf >> Buf):<1> bool
fun selftest_fixture_path(root: string, relative: string):<1> Buf
