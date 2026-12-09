(* SZ_MAX, Sz and the ADD_FITS family for the proven positions of the private groups. *)
staload "foundation/arith.sats"

(* The one parse of a plain int that a record field or a face hands over (a row count, a row,
   a depth): a natural stays as it is, a negative value is ~1. Every caller tests the result's
   sign where it used to test the raw value, so the branches are the same. *)
fun app_nat_gate(x: int): [k:int | ~1 <= k] int(k) = let
    val k = airlock_int(x)
in
    if k >= 0 then k else ~1
end
