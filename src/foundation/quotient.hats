(* A natural over a positive divisor (the pixel metrics of data_font, the search panel rows, the
   render gate and the work rate): the named arith_ndiv, so a strict and a plain file divide alike. *)
(* A natural quotient by a positive divisor is natural and at most the dividend (prelude DIVMOD lemmas). *)
prfn quotient_le{x,y:int | x >= 0; y >= 1}(): [0 <= ndiv(x,y); ndiv(x,y) <= x] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval [e:int] pe = mul_istot{q,y - 1}()
    prval () = mul_nat_nat_nat(pe)
    prval p1 = mul_make{q,1}()
    prval pall = mul_distribute(pe, p1)
    prval () = mul_isfun(pall, pq)
in
end

fun quotient{x:nat}{y:pos}(x: int(x), y: int(y)): [q:nat | q <= x] int(q) = let
    prval () = quotient_le{x,y}()
in
    arith_ndiv(x, y)
end
