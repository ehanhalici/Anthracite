(* ---- powers of two ----
   A bit count k is turned into the power p = 2^k that bounds the value of k
   bits. The relation is the prelude's EXP2 proof; the constants below are the few fixed bounds the
   decoder needs. *)

prfn exp2_const_6(): EXP2(6, 64) = EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas()))))))

prfn exp2_const_14(): EXP2(14, 16384) = let
    prval p6 = exp2_const_6()
in
    EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(p6))))))))
end

(* ---- the inflate bit reader ----
   The window holds at most 24 bits: it is refilled, from empty,
   with up to three bytes of the stream (the bytes the refill takes are consumed from the stream
   whether or not their bits are read: a stored block starts after them). p is the next byte to
   take, n the stream length, nb the bits held and acc their value, bit 0 first. A read past the end
   of the stream sets err and yields 0. *)
typedef BitSOf(c:int) = @{
    p = Sz,
    n = [m:nat | m <= c; m <= SZ_MAX] int(m),
    nb = [k:nat | k <= 24] int(k),
    acc = [a:nat | a < 16777216] int(a),
    err = Toggle
}

(* Takes up to three bytes, from an empty window. *)
fun bitfill{c:nat}(src: !BufN(c), st: &BitSOf(c)):<!ntm,!wrt> void = let
    val p0 = st.p
    val n = st.n
in
    if p0 >= n then
        ()
    else let
        val b0 = bufn_get(src, p0)
        val p1 = p0 + 1
    in
        if p1 >= n then let
            val () = st.acc := b0
            val () = st.nb := 8
            val () = st.p := p1
        in
        end else let
            val b1 = bufn_get(src, p1)
            val p2 = p1 + 1
        in
            if p2 >= n then let
                val () = st.acc := b0 + 256 * b1
                val () = st.nb := 16
                val () = st.p := p2
            in
            end else let
                val b2 = bufn_get(src, p2)
                val () = st.acc := b0 + 256 * b1 + 65536 * b2
                val () = st.nb := 24
                val () = st.p := p2 + 1
            in
            end
        end
    end
end

fun read_one_bit{c:nat}(src: !BufN(c), st: &BitSOf(c)):<!ntm,!wrt> [b:nat | b <= 1] int(b) = let
    val () = if st.nb < 1 then bitfill(src, st) else ()
    val nb = st.nb
in
    if nb < 1 then let
        val () = st.err := On
    in
        0
    end else let
        val a = st.acc
        val () = st.acc := a / 2
        val () = st.nb := nb - 1
    in
        a % 2
    end
end

(* k bits, least significant first, with the power p = 2^k that bounds the value. w = 2^i is the
   weight of the next bit and acc < w the value so far. *)
fun bits_loop{c:nat}{k,i:nat | i <= k; k <= 14}{w,a:nat | a < w}{p:pos} .<k-i>. (
    pfw: EXP2(i, w), pfk: EXP2(k, p) | src: !BufN(c),
    st: &BitSOf(c),
    k: int(k),
    i: int(i),
    w: int(w),
    acc: int(a)
):<!ntm,!wrt> [q,v:nat | v < q; q == p] @(int(q), int(v)) =
    if i >= k then let
        prval () = exp2_isfun(pfw, pfk)
    in
        @(w, acc)
    end else let
        prval () = exp2_is_mono(pfw, pfk)
        prval () = exp2_is_mono(pfk, exp2_const_14())
        val b = read_one_bit(src, st)
        val acc2 = (if b = 1 then acc + w else acc): [a2:nat | a2 < 2 * w] int(a2)
    in
        bits_loop(EXP2ind(pfw), pfk | src, st, k, i + 1, 2 * w, acc2)
    end

(* The value of k bits and the power 2^k that bounds it. *)
fun read_bits{c:nat}{k:nat | k <= 14}(
    src: !BufN(c),
    st: &BitSOf(c),
    k: int(k)
):<!ntm,!wrt> [p,v:nat | v < p; p <= 16384] (EXP2(k, p) | @(int(p), int(v))) = let
    prval [p:int] pfk = exp2_istot{k}()
    prval () = exp2_ispos(pfk)
    prval () = exp2_is_mono(pfk, exp2_const_14())
    val @(q, v) = bits_loop(EXP2bas(), pfk | src, st, k, 0, 1, 0)
in
    (pfk | @(q, v))
end
