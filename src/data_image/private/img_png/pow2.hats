(* Defense only: the decoder entry checks every length and dimension (be32 reads
   are never negative; sizes are bounded by png_fit and the chunk walk), so no
   negative bound reaches here. If one did, it is recorded and the loop runs zero
   times; the counters below are naturals, so every loop is decreasing. *)
fun nat_of(x: int): [m:nat] int(m) = let
    val i = airlock_int(x)
in
    if i >= 0 then
        i
    else let
        val () = println!("event=png_decode status=rejected reason=negative_bound")
    in
        0
    end
end

fun pow2_loop{n:nat} .<n>. (n: int(n), acc: int): int =
    if n <= 0 then
        acc
    else
        pow2_loop(n - 1, imul(acc, 2))

fun pow2(n: int): int = pow2_loop(nat_of(n), 1)

fun ishl(a: int, n: int): int = imul(a, pow2(n))

fun ishr(a: int, n: int): int = if n <= 0 then a else idiv(a, ishl(1, n))

fun iand(a: int, n: int): int = anth_iand(a, n)

(* The inflate input is an owned copy of the borrowed bytes; a byte outside
   [0, capacity) reads as 0, so a truncated stream ends on its own checks. *)
fun src_byte{c:nat}(src: !BufN(c), p: int): int = let
    val q = airlock_int(p)
in
    if q >= 0 then (
        if q < bufn_capacity(src) then
            bufn_get(src, q)
        else
            0
    ) else
        0
end

(* The Huffman work table is 4096 words. Every index the decoder forms is a
   fixed layout offset plus a symbol count of at most 320, so it is below 4096;
   the clamp makes that a typed fact and no input can leave the table. *)
fun tab_ix(i: int): [k:nat | k < 4096] int(k) = let
    val k = airlock_int(i)
in
    if k >= 0 then
        (if k < 4096 then k else 4095)
    else
        0
end

fun tab_get(tab: !BufN(16384), i: int): int = let
    val k = tab_ix(i)
in
    bufn_get32(tab, k)
end

fun tab_set(tab: !BufN(16384), i: int, v: int): void = let
    val k = tab_ix(i)
in
    bufn_set32(tab, k, v)
end

#define CLN 0
#define CC 32
#define CS 48
#define LN 80
#define LC 400
#define LS 416
#define DC 704
#define DS 720
#define OFS 760

typedef BitS = @{
    p = int,
    nb = int,
    acc = int,
    err = Toggle
}

fun bzero_loop{n,i:nat | i <= n} .<n-i>. (b: !BufN(16384), i: int(i), n: int(n)): void =
    if i >= n then
        ()
    else let
        val () = tab_set(b, i, 0)
    in
        bzero_loop(b, i + 1, n)
    end

fun zero_buffer_range(b: !BufN(16384), i: int, n: int): void = let
    val nn = nat_of(n)
    val ii = nat_of(i)
in
    if ii <= nn then bzero_loop(b, ii, nn) else ()
end

(* The bit window refills a byte at a time while fewer than 24 bits are held;
   from any held count in [0, 24) that is at most three refills. *)
fun bitfill_loop{c:nat}{k:nat} .<k>. (k: int(k), src: !BufN(c), n: int, st: &BitS >> _): void =
    if k <= 0 then
        ()
    else if ige(st.nb, 24) orelse ige(st.p, n) then
        ()
    else let
        val () = st.acc := iadd(st.acc, ishl(src_byte(src, st.p), st.nb))
        val () = st.nb := iadd(st.nb, 8)
        val () = st.p := iadd(st.p, 1)
    in
        bitfill_loop(k - 1, src, n, st)
    end

fun bitfill{c:nat}(src: !BufN(c), n: int, st: &BitS >> _): void = bitfill_loop(3, src, n, st)

fun read_one_bit{c:nat}(src: !BufN(c), n: int, st: &BitS >> _): int = let
    val () = if ilt(st.nb, 1) then bitfill(src, n, st) else ()
in
    if ilt(st.nb, 1) then let
        val () = st.err := On
    in
        0
    end else let
        val v = iand(st.acc, 1)
        val () = st.acc := ishr(st.acc, 1)
        val () = st.nb := isub(st.nb, 1)
    in
        v
    end
end

fun bitsk_loop{c:nat}{k,i:nat | i <= k} .<k-i>. (
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    k: int(k),
    acc: int,
    i: int(i)
): int =
    if i >= k then
        acc
    else
        bitsk_loop(src, n, st, k, iadd(acc, imul(read_one_bit(src, n, st), ishl(1, i))), i + 1)

fun read_bits_accumulated{c:nat}(
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    k: int,
    acc: int,
    i: int
): int = let
    val kk = nat_of(k)
    val ii = nat_of(i)
in
    if ii <= kk then
        bitsk_loop(src, n, st, kk, acc, ii)
    else
        acc
end

fun read_bits{c:nat}(src: !BufN(c), n: int, st: &BitS >> _, k: int): int =
    read_bits_accumulated(src, n, st, k, 0, 0)

fun bitalign(st: &BitS >> _): void = let
    val () = st.acc := 0
    val () = st.nb := 0
in
end

fun count_lens_loop{n,s:nat | s <= n} .<n-s>. (
    tab: !BufN(16384),
    len0: int,
    nsym: int(n),
    c0: int,
    s: int(s)
): void =
    if s >= nsym then
        ()
    else let
        val L = tab_get(tab, iadd(len0, s))
        val () =
            if igt(L, 0) andalso ilt(L, 16) then
                tab_set(tab, iadd(c0, L), iadd(tab_get(tab, iadd(c0, L)), 1))
            else
                ()
    in
        count_lens_loop(tab, len0, nsym, c0, s + 1)
    end

fun count_lens(tab: !BufN(16384), len0: int, nsym: int, c0: int, s: int): void = let
    val nn = nat_of(nsym)
    val ss = nat_of(s)
in
    if ss <= nn then
        count_lens_loop(tab, len0, nn, c0, ss)
    else
        ()
end

fun fill_offs_loop{l:nat | l <= 15} .<15-l>. (tab: !BufN(16384), c0: int, len: int(l)): void =
    if len >= 15 then
        ()
    else let
        val () = tab_set(
            tab,
            iadd(OFS, iadd(len, 1)),
            iadd(tab_get(tab, iadd(OFS, len)), tab_get(tab, iadd(c0, len)))
        )
    in
        fill_offs_loop(tab, c0, len + 1)
    end

fun fill_offs(tab: !BufN(16384), c0: int): void = fill_offs_loop(tab, c0, 1)

fun place_syms_loop{n,s:nat | s <= n} .<n-s>. (
    tab: !BufN(16384),
    len0: int,
    nsym: int(n),
    s0: int,
    s: int(s)
): void =
    if s >= nsym then
        ()
    else let
        val L = tab_get(tab, iadd(len0, s))
        val () =
            if igt(L, 0) andalso ilt(L, 16) then let
                val slot = tab_get(tab, iadd(OFS, L))
                val () = tab_set(tab, iadd(s0, slot), s)
                val () = tab_set(tab, iadd(OFS, L), iadd(slot, 1))
            in
            end else
                ()
    in
        place_syms_loop(tab, len0, nsym, s0, s + 1)
    end

fun place_syms(tab: !BufN(16384), len0: int, nsym: int, s0: int, s: int): void = let
    val nn = nat_of(nsym)
    val ss = nat_of(s)
in
    if ss <= nn then
        place_syms_loop(tab, len0, nn, s0, ss)
    else
        ()
end

fun huff_build(tab: !BufN(16384), len0: int, nsym: int, c0: int, s0: int): void = let
    val () = zero_buffer_range(tab, c0, iadd(c0, 16))
    val () = count_lens(tab, len0, nsym, c0, 0)
    val () = zero_buffer_range(tab, OFS, iadd(OFS, 16))
    val () = tab_set(tab, iadd(OFS, 1), 0)
    val () = fill_offs(tab, c0)
in
    place_syms(tab, len0, nsym, s0, 0)
end

(* A code is at most 15 bits long: the counter is the bit length, 1..16. *)
fun hdec_loop{c:nat}{l:nat | l <= 16} .<16-l>. (
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    c0: int,
    s0: int,
    len: int(l),
    code: int,
    first: int,
    index: int
): int =
    if len >= 16 then
        ~1
    else if is_on(st.err) then
        ~1
    else let
        val bit = read_one_bit(src, n, st)
        val code2 = iadd(imul(code, 2), bit)
        val count = tab_get(tab, iadd(c0, len))
        val lim = iadd(first, count)
    in
        if ilt(code2, lim) then
            tab_get(tab, iadd(s0, iadd(index, isub(code2, first))))
        else
            hdec_loop(src, n, st, tab, c0, s0, len + 1, code2, imul(lim, 2), iadd(index, count))
    end

fun decode_huffman_code{c:nat}(
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    c0: int,
    s0: int,
    len: int,
    code: int,
    first: int,
    index: int
): int = let
    val l = nat_of(len)
in
    if l <= 16 then
        hdec_loop(src, n, st, tab, c0, s0, l, code, first, index)
    else
        ~1
end

fun decode_huffman_symbol{c:nat}(
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    c0: int,
    s0: int
): int = decode_huffman_code(src, n, st, tab, c0, s0, 1, 0, 0, 0)

fun deflate_length_extra_bits(c: int): int =
    if ilt(c, 265) orelse ieq(c, 285) then
        0
    else
        idiv(isub(c, 261), 4)

fun lbase0_loop{e:nat} .<e>. (e: int(e), acc: int): int =
    if e <= 1 then
        iadd(acc, 11)
    else
        lbase0_loop(e - 1, iadd(acc, ishl(4, isub(e, 1))))

fun lbase0(e: int): int = lbase0_loop(nat_of(e), 0)

fun length_of{c:nat}(src: !BufN(c), n: int, st: &BitS >> _, c: int): int =
    if ilt(c, 265) then
        iadd(3, isub(c, 257))
    else if ieq(c, 285) then
        258
    else let
        val e = deflate_length_extra_bits(c)
        val g = isub(c, iadd(265, imul(isub(e, 1), 4)))
        val extra = read_bits(src, n, st, e)
    in
        iadd(iadd(lbase0(e), imul(g, ishl(1, e))), extra)
    end

fun dextra(c: int): int = if ilt(c, 4) then 0 else idiv(isub(c, 2), 2)

fun dbase0_loop{e:nat} .<e>. (e: int(e), acc: int): int =
    if e <= 0 then
        iadd(acc, 1)
    else if e <= 1 then
        iadd(acc, 5)
    else
        dbase0_loop(e - 1, iadd(acc, ishl(1, e)))

fun dbase0(e: int): int = dbase0_loop(nat_of(e), 0)
