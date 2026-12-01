(* The proofs and template bodies of the proven arithmetic face
   (foundation/arith.sats). Bodies call the unchecked int32 bindings of
   airlock.sats by name, never the operators, so including arith_strict.hats
   in a user file cannot make them recurse through the overloads. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"

(* A*B - a*b = (A - a)*b + A*(B - b), a sum of two natural products. *)
primplement arith_mul_nat_bound{A,B}{a,b}{c}(pf) = let
    prval () = mul_nat_nat_nat(pf)
    prval pa = mul_make{A - a,b}()
    prval () = mul_nat_nat_nat(pa)
    prval pb = mul_make{A,B - b}()
    prval () = mul_nat_nat_nat(pb)
    prval pab = mul_distribute2(pf, pa)
    prval pAB = mul_distribute(pab, pb)
    prval () = mul_elim(pAB)
in
    ()
end

(* Each sign case is a product of two naturals below their bounds. *)
primplement arith_mul_bound_lemma{A,B}{a,b,c}(pf) = let
    prval () = mul_gte_gte_gte{A,B}()
in
    sif a >= 0 then (
        sif b >= 0 then
            arith_mul_nat_bound{A,B}(pf)
        else let
            prval () = arith_mul_nat_bound{A,B}(mul_negate2(pf))
        in
            ()
        end
    ) else (
        sif b >= 0 then let
            prval () = arith_mul_nat_bound{A,B}(mul_negate(pf))
        in
            ()
        end else let
            prval () = arith_mul_nat_bound{A,B}(mul_negate(mul_negate2(pf)))
        in
            ()
        end
    )
end

implement{} arith_mul_bounded{A,B}{a,b}(a, b) = let
    prval pf = mul_make{a,b}()
    prval () = arith_mul_bound_lemma{A,B}(pf)
in
    (pf | arith_mul(a, b))
end
