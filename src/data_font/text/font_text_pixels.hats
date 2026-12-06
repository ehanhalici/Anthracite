(* The pixel width of a text width in 26.6 units: the quotient by 64, one more when a remainder is left. A width is a
   natural (font_span_width), so the quotient and the remainder are exact; one more than the quotient is written as the
   width minus what is left of it (a subtraction of naturals), which fits whatever the width, so no overflow test is
   needed. Written with the named operations so a file that has not opted into arith_strict may include it. *)
fun pixels{w:nat}(value: int(w)): [p:nat] int(p) = let
    val whole = arith_ndiv(value, 64)
    val rest = arith_nmod(value, 64)
in
    if rest = 0 then
        whole
    else
        arith_sub(value, arith_sub(arith_sub(value, whole), 1))
end
