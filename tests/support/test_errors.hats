#ifndef ANTHRACITE_TEST_ERRORS_HATS
#define ANTHRACITE_TEST_ERRORS_HATS

staload "airlock.sats"

(* An error count accumulated through plain-int test helpers, narrowed once at the
   end of a contract function. A negative count is impossible by construction; if it
   ever appears it is logged and counted as one more error, never accepted. *)
fun test_errors_nat(count: int): [n:nat] int(n) = let
  val [c:int] c = airlock_int(count)
in
  if c >= 0 then c else let
    val () = println!("event=test_errors_negative count=", c)
  in 1 end
end

(* One error for a failed check, none for a passed one; the range lets accumulators
   stay proven natural numbers. *)
fun test_miss(ok: bool): [x:nat | x <= 1] int(x) = if ok then 0 else 1

#endif
