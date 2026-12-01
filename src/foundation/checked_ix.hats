#ifndef ANTHRACITE_CHECKED_IX_HATS
#define ANTHRACITE_CHECKED_IX_HATS

(* A C or arithmetic int result read once against the range its public .sats
   face states (ATS022), so the face carries the fact and callers need no
   re-check. A value outside the range is a broken producer: it is recorded as
   event=int_range status=rejected op=<site> value=<x> and the nearest value
   inside the range (the end the producer's contract names) is returned, never
   silently. airlock_int carries no claim; the tests here establish the bound. *)

(* 0 <= x <= k; a value below 0 gives 0, above k gives k. *)
fn checked_upto{k:nat}(site: string, x: int, k: int(k)): [r:nat | r <= k] int(r) = let
    val i = airlock_int(x)
in
    if i < 0 then let
        val () = println!("event=int_range status=rejected op=", site, " value=", x)
    in
        0
    end else if i <= k then
        i
    else let
        val () = println!("event=int_range status=rejected op=", site, " value=", x)
    in
        k
    end
end

(* 0 <= x. *)
fn checked_nat(site: string, x: int): [r:nat] int(r) = let
    val i = airlock_int(x)
in
    if i >= 0 then
        i
    else let
        val () = println!("event=int_range status=rejected op=", site, " value=", x)
    in
        0
    end
end

(* ~1 <= x (the failure sentinel ~1 or a natural count). The sentinel is the proven negation
   arith_neg(1) (airlock.sats), so this header adds no checked arithmetic to a unit that is
   not strict (foundation/arith_strict.hats). *)
fn checked_or_neg1(site: string, x: int): [r:int | r >= ~1] int(r) = let
    val i = airlock_int(x)
in
    if i >= arith_neg(1) then
        i
    else let
        val () = println!("event=int_range status=rejected op=", site, " value=", x)
    in
        arith_neg(1)
    end
end

(* lo <= x <= hi (lo and hi static); a value outside gives the nearer end. *)
fn checked_between{lo,hi:int | lo <= hi}(
    site: string,
    x: int,
    lo: int(lo),
    hi: int(hi)
): [r:int | lo <= r; r <= hi] int(r) = let
    val i = airlock_int(x)
in
    if i < lo then let
        val () = println!("event=int_range status=rejected op=", site, " value=", x)
    in
        lo
    end else if i <= hi then
        i
    else let
        val () = println!("event=int_range status=rejected op=", site, " value=", x)
    in
        hi
    end
end

(* 0 or 1. *)
fn checked_flag(site: string, x: int): [r:nat | r <= 1] int(r) = checked_upto(site, x, 1)

#endif
