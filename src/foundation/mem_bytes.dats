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

(* clamp: an element is a record of a few fields; one of more than SZ_MAX bytes counts as SZ_MAX *)
fn{} element_bytes{e:int}(element: size_t(e)):<> [b:nat | b <= SZ_MAX] llint(b) = let
    prval () = lemma_g1uint_param(element)
in
    if element <= i2sz(SZ_MAX_VALUE) then
        g1int2int_int_llint(g1uint2int_size_int(element))
    else
        1073741823LL
end

implement{} mem_bytes_array{n}{e}(count, element) = let
    val [b:int] b = element_bytes(element)
    prval pf = mul_make{n,b}()
    prval () = arith_mul_nat_bound{SZ_MAX,SZ_MAX}(pf)
in
    llint_mul(g1int2int_int_llint(count), b)
end

(* clamp: past 2^62 bytes every budget is spent *)
implement{} mem_bytes_add(a, b) =
    if a <= llint_sub(4611686018427387904LL, b) then
        llint_add(a, b)
    else
        4611686018427387904LL

(* clamp: a total holds every charge it gives back, so it does not go below 0 *)
implement{} mem_bytes_less(a, b) = if b <= a then llint_sub(a, b) else 0LL
