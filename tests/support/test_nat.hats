#ifndef ANTHRACITE_TEST_NAT_HATS
#define ANTHRACITE_TEST_NAT_HATS

staload "airlock.sats"

(* A plain test number that must be a natural: a negative one is a broken fixture and stops the
   test. *)
fun test_nat(value: int): Nat = let
    val v = int_of_llint(llint_of_any_int(value))
in
    if v >= 0 then
        v
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_number value=", value)
        val code = anth_die_int()
        val () = seen_int(airlock_int(code)) (* anth_die_int aborts; the code is only here to type the branch *)
    in
        0
    end
end

(* A plain test number that must be below limit. *)
fun test_below{l:pos}(value: int, limit: int(l)): natLt(l) = let
    val v = test_nat(value)
in
    if v < limit then
        v
    else let
        val () = println!("event=test_fixture status=rejected reason=out_of_range value=", value)
        val code = anth_die_int()
        val () = seen_int(airlock_int(code)) (* anth_die_int aborts; the code is only here to type the branch *)
    in
        0
    end
end

#endif
