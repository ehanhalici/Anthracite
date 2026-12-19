(* The quotient of a natural by 64 and what is left of it: 64 * q <= w < 64 * q + 64 (prelude DIVMOD lemmas). *)
prfn units_quotient{w:nat}(): [64 * ndiv(w,64) <= w; w < 64 * ndiv(w,64) + 64] void = let
    prval [q:int,r:int] pdm = divmod_istot{w,64}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval () = mul_elim(pq)
in
end

(* The pixel width of a text width in 26.6 units: the quotient by 64, one more when a remainder is left. A width is at
   most 64 * SPAN_PX_MAX (font_span_width), so the pixel width is at most SPAN_PX_MAX, a screen coordinate. Written
   with the named operations so a file that has not opted into arith_strict may include it. *)
fun pixels{w:nat | w <= SPAN_WIDTH_MAX}(
    value: int(w)
):<!ntm> [p:nat | p <= SPAN_PX_MAX] int(p) = let
    prval () = units_quotient{w}()
    val whole = arith_ndiv(value, 64)
    val rest = arith_sub(value, arith_mul(whole, 64))
in
    if rest = 0 then whole else arith_add(whole, 1)
end
