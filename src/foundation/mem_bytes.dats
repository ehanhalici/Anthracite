(* The template bodies of the memory accounting face (foundation/mem_bytes.sats). Bodies call the
   unchecked 64-bit bindings of airlock.sats by name. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"
staload "foundation/mem_bytes.sats"

implement{} mem_bytes_of_size{n}(n) = g1int2int_int_llint(n)

(* clamp: a count or an element size is never negative; one that were counts as 0 bytes *)
fn{} natural(v: int):<> [r:nat | r <= I32_MAX] llint(r) = let
    val w = llint_of_any_int(v)
in
    if w < 0LL then 0LL else w
end

implement{} mem_bytes_array(count, element) = let
    val [a:int] a = natural(count)
    val [b:int] b = natural(g0uint2int_size_int(element))
    prval pf = mul_make{a,b}()
    prval () = arith_mul_nat_bound{I32_MAX,I32_MAX}(pf)
in
    llint_mul(a, b)
end

(* clamp: past 2^62 bytes every budget is spent *)
implement{} mem_bytes_add(a, b) =
    if a <= llint_sub(4611686018427387904LL, b) then
        llint_add(a, b)
    else
        4611686018427387904LL

(* clamp: a total holds every charge it gives back, so it does not go below 0 *)
implement{} mem_bytes_less(a, b) = if b <= a then llint_sub(a, b) else 0LL
