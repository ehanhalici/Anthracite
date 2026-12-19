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

(* The divisor times the quotient of a natural is at most the natural (prelude DIVMOD lemmas). *)
prfn quotient_mul_le{x:nat}{y:pos}(): [y * ndiv(x,y) <= x] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval () = mul_elim(pq)
in
end

fn quotient{x:nat}{y:pos}(x: int(x), y: int(y)):<> [q:nat | q <= x] int(q) = let
    prval () = quotient_le{x,y}()
in
    arith_ndiv(x, y)
end

(* A natural below b divisors has a quotient below b: from q >= b the dividend would be at least
   b * y. *)
prfn quotient_lt{x:nat}{y:pos}{b,p:int | x < p}(pbound: MUL(b, y, p)): [ndiv(x,y) < b] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
in
    sif q >= b then let
        prval pe = mul_make{q - b,y}()
        prval () = mul_nat_nat_nat(pe)
        prval pall = mul_distribute2(pbound, pe)
        prval () = mul_isfun(pall, pq)
    in
    end else
        ()
end

(* The start of the h wide step that x lies in: the largest multiple of h at or below x. *)
fn step_start{x:nat | x <= 2147483647}{h:pos}(
    x: int(x),
    h: int(h)
):<> [p:nat | p <= x; x < p + h] int(p) = let
    prval [q:int,r:int] pdm = divmod_istot{x,h}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval () = mul_elim(pq)
in
    arith_mul{q,h}(arith_ndiv(x, h), h)
end

(* Half of a screen difference rounded toward zero, as C divides. *)
fn px_half{d:int | ~2147483647 <= d; d <= 2147483647}(
    d: int(d)
):<> [q:int | d - 1 <= 2 * q; 2 * q <= d + 1] int(q) =
    if d >= 0 then
        arith_ndiv(d, 2)
    else
        arith_sub(0, arith_ndiv(arith_sub(0, d), 2))
