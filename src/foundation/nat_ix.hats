#ifndef ANTHRACITE_NAT_IX_HATS
#define ANTHRACITE_NAT_IX_HATS

(* A dynamic int read as a natural number, once, at the edge where it enters
   indexed code: Some_vt(n) with the static fact n >= 0, or None_vt() when it
   is negative. The caller rejects the None case visibly (record the reason and
   stop), never clamps it to 0. Proven: airlock_int carries no claim, the test
   below establishes the bound. *)
fn nat_ix(x: int):<> Option_vt([n:nat] int(n)) = let
    val i = airlock_int(x)
in
    if i >= 0 then Some_vt(i) else None_vt()
end

#endif
