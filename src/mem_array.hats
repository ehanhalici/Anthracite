(* The typed-array templates of mem.sats: every array they make is charged to mem_live and every
   release refunds the same bytes (mem_array_bytes below; mem_array_charge / mem_array_refund in
   mem.dats). Include this header in the unit that makes, grows or releases a typed array; the
   unit staloads mem.sats. *)
#ifndef ANTHRACITE_MEM_ARRAY_HATS
#define ANTHRACITE_MEM_ARRAY_HATS

staload "foundation/arith.sats"

(* n elements of e bytes each are at most SZ_MAX bytes when n is at most SZ_MAX / e. *)
extern prfun array_bytes_fit{e:pos}{q,r:int}{n:nat | n <= q}{b:int}(
    limit: DIVMOD(SZ_MAX, e, q, r),
    bytes: MUL(n, e, b)
): [0 <= b; b <= SZ_MAX] void

primplement array_bytes_fit{e}{q,r}{n}{b}(limit, bytes) = let
    prval () = mul_nat_nat_nat(bytes)
    prval spare = mul_make{q - n,e}()
    prval () = mul_nat_nat_nat(spare)
in
    mul_is_commutative(mul_commute(divmod_elim(limit)), mul_distribute2(bytes, spare))
end

(* The bytes of n elements of a, at most SZ_MAX: n is compared with SZ_MAX / sizeof(a) before
   the product is formed, so the product never wraps; the division is by the instance's
   constant size and folds at compile time. More is refused (mem_array_refused stops the
   process before anything is allocated). *)
fun{a:vt@ype} mem_array_bytes{n:nat}(n: size_t(n)):<1> Sz = let
    val elt = sizeof<a>
in
    if elt > i2sz(0) then let
        val (limit_pf | limit) = g1uint_div2(i2sz(SZ_MAX_VALUE), elt)
    in
        if n <= limit then let
            prval () = array_bytes_fit(limit_pf, mul_make{n,sizeof(a)}())
        in
            g1uint2int_size_int(g1uint_mul_size(n, elt))
        end else
            mem_array_refused(n, elt)
    end else
        0
end

implement{a} mem_array_make_elt{n}(n, x) = let
    val () = mem_array_charge(mem_array_bytes<a>(n))
in
    arrayptr_make_elt<a>(n, x)
end

implement{a} mem_array_make_list_vt{n}(n, xs) = let
    val () = mem_array_charge(mem_array_bytes<a>(i2sz(n)))
in
    arrayptr_make_list_vt<a>(n, xs)
end

implement{} mem_array_make_range{n}(n) = let
    val () = mem_array_charge(mem_array_bytes<int>(i2sz(n)))
in
    arrayptr_make_intrange(0, n)
end

implement{a} mem_array_free{l}{n}(A, n) = let
    val () = arrayptr_free(A)
in
    mem_array_refund(mem_array_bytes<a>(n))
end

implement{a} mem_array_ptr_alloc{n}(n) = let
    val () = mem_array_charge(mem_array_bytes<a>(n))
in
    array_ptr_alloc<a>(n)
end

implement{a} mem_array_ptr_free{l}{n}(pf, pfgc | p, n) = let
    val () = array_ptr_free(pf, pfgc | p)
in
    mem_array_refund(mem_array_bytes<a>(n))
end

(* Elements [i, n) of source into the same places of target. *)
fun{a:t@ype} mem_array_copy_from{l1,l2:addr}{n,m,i:nat | n <= m; i <= n} .<n-i>. (
    source: !arrayptr(a, l1, n),
    target: !arrayptr(a, l2, m),
    i: size_t(i),
    n: size_t(n)
):<!wrt> void =
    if i < n then let
        val () = arrayptr_set_at<a>(target, i, arrayptr_get_at<a>(source, i))
    in
        mem_array_copy_from<a>(source, target, succ(i), n)
    end else
        ()

implement{a} mem_array_grow{l}{n,m}(A, n, m, x) = let
    val grown = mem_array_make_elt<a>(m, x)
    val () = mem_array_copy_from<a>(A, grown, i2sz(0), n)
    val () = mem_array_free<a>(A, n)
in
    grown
end

#endif
