(* The template bodies of the document coordinate faces (foundation/doc_pixel.sats). Bodies call
   the unchecked 64-bit bindings of airlock.sats by name. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"

implement{} llint_of_int{v}(v) = g1int2int_int_llint(v)

implement{} docpx_offset{a}{b}(y, from) = let
    val off = llint_sub(y, from)
in
    (* clamp: a y more than 2^30 pixels above or below the view is outside every window *)
    if off > 1073741824LL then
        1073741824
    else if llint_add(off, 1073741824LL) < 0LL then
        arith_sub(0, 1073741824)
    else
        int_of_llint(off)
end

implement{} docpx_rows{r,h}(rows, lh) = let
    prval pf = mul_make{r,h}()
    prval () = arith_mul_nat_bound{DOC_PX_ROWS,DOC_PX_ROW}(pf)
in
    llint_mul(llint_of_int(rows), llint_of_int(lh))
end

(* v = q * 2^30 + r with 0 <= r < 2^30 (the prelude DIVMOD lemmas): q <= 2^30 since v <= 2^60. *)
implement{} docpx_split{v}(v) = let
    prval [q:int,r:int] pdm = divmod_istot{v,DOC_PX_WORD}()
    prval () = divmod_mul_elim(pdm)
    val word = llint_of_int(DOC_PX_WORD_VALUE)
    val high = llint_ndiv(v, word)
    val low = llint_sub(v, llint_mul(high, word))
in
    @(int_of_llint(high), int_of_llint(low))
end

implement{} docpx_join(hi, lo) =
    llint_add(llint_mul(llint_of_int(hi), llint_of_int(DOC_PX_WORD_VALUE)), llint_of_int(lo))
