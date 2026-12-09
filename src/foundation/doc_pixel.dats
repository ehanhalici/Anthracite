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

implement{} docpx_rows{r,h}(rows, lh) = let
    prval pf = mul_make{r,h}()
    prval () = arith_mul_nat_bound{DOC_PX_ROWS,DOC_PX_ROW}(pf)
in
    llint_mul(llint_of_int(rows), llint_of_int(lh))
end
