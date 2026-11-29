fun dist_of{c:nat}(src: !BufN(c), n: int, st: &BitS >> _, c: int): int =
    if ilt(c, 4) then
        iadd(c, 1)
    else let
        val e = dextra(c)
        val g = isub(c, iadd(2, imul(e, 2)))
        val extra = read_bits(src, n, st, e)
    in
        iadd(iadd(dbase0(e), imul(g, ishl(1, e))), extra)
    end

(* A back-reference copies len bytes from dist behind the end of the window.
   The window is grown once (buf_ensure) and viewed once; the reads
   (index < end) and writes (index < end + len) are then proven. *)
fun copy_loop{nd:nat}{b,ln:nat | b + ln <= nd}{d:nat | d <= b}{i:nat | i <= ln} .<ln-i>. (
    dst: !BufN(nd),
    b: int(b),
    d: int(d),
    ln: int(ln),
    i: int(i)
): void =
    if i >= ln then
        ()
    else let
        val by = bufn_get(dst, b - d + i)
        val () = bufn_set(dst, b + i, by)
    in
        copy_loop(dst, b, d, ln, i + 1)
    end

(* False when the span does not fit: the caller rejects the stream. *)
fun copy_out_bn{nd:nat}(dst: !BufN(nd), b0: int, dist: int, len: int): bool = let
    val b = airlock_int(b0)
    val d = airlock_int(dist)
    val ln = airlock_int(len)
in
    if b < 0 then
        false
    else if ln < 0 then
        false
    else if d < 0 then
        false
    else if d > b then
        false
    else if b + ln > bufn_capacity(dst) then
        false
    else let
        val () = copy_loop(dst, b, d, ln, 0)
        val () = bufn_set_len(dst, b + ln)
    in
        true
    end
end

fun copy_out(dst: &Buf >> _, dist: int, len: int): bool = let
    val b0 = buf_len(dst)
    val () = buf_ensure(dst, iadd(b0, len))
    val () = buf_index_var(dst)
    val ok = copy_out_bn(dst, b0, dist, len)
    val () = buf_unindex_var(dst)
in
    ok
end

datatype DeflateSym =
      SymBad
    | SymEnd
    | SymLit
    | SymLen

fun sym_kind(s: int): DeflateSym =
    if ilt(s, 0) then
        SymBad()
    else if ieq(s, 256) then
        SymEnd()
    else if ilt(s, 256) then
        SymLit()
    else
        SymLen()

(* One unit of the output budget is spent per symbol; every symbol appends at
   least one byte and the loop already stops past PNG_MAX_INFLATE_BYTES output
   bytes. *)
fun symloop_loop{c:nat}{r:nat} .<r,1>. (
    rem: int(r),
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    dst: &Buf >> _
): int =
    if rem <= 0 then
        0
    else if igt(buf_len(dst), PNG_MAX_INFLATE_BYTES) orelse is_on(st.err) then
        0
    else let
        val s = decode_huffman_symbol(src, n, st, tab, LC, LS)
        val k = sym_kind(s)
    in
        case+ k of
        | SymBad() => 0
        | SymEnd() => 1
        | SymLit() => let
                val () = buf_push(dst, s)
            in
                symloop_loop(rem - 1, src, n, st, tab, dst)
            end
        | SymLen() => sym_copy(rem, src, n, st, tab, dst, s)
    end

and sym_copy{c:nat}{r:pos} .<r,0>. (
    rem: int(r),
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    dst: &Buf >> _,
    s: int
): int = let
    val ln = length_of(src, n, st, s)
    val dc = decode_huffman_symbol(src, n, st, tab, DC, DS)
    val dist = dist_of(src, n, st, dc)
in
    if ile(dist, 0) orelse igt(dist, buf_len(dst)) then
        0
    else if copy_out(dst, dist, ln) then
        symloop_loop(rem - 1, src, n, st, tab, dst)
    else
        0
end

fun symloop{c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int =
    symloop_loop(PNG_MAX_INFLATE_BYTES + 1, src, n, st, tab, dst)

fun set_fixed_loop{i:nat | i <= 288} .<288-i>. (tab: !BufN(16384), i: int(i)): void =
    if i >= 288 then
        ()
    else let
        val L =
            if ilt(i, 144) then
                8
            else if ilt(i, 256) then
                9
            else if ilt(i, 280) then
                7
            else
                8
        val () = tab_set(tab, iadd(LN, i), L)
    in
        set_fixed_loop(tab, i + 1)
    end

fun set_fixed(tab: !BufN(16384)): void = set_fixed_loop(tab, 0)

fun set_dist5_loop{i:nat | i <= 32} .<32-i>. (tab: !BufN(16384), i: int(i)): void =
    if i >= 32 then
        ()
    else let
        val () = tab_set(tab, iadd(iadd(LN, 288), i), 5)
    in
        set_dist5_loop(tab, i + 1)
    end

fun set_dist5(tab: !BufN(16384)): void = set_dist5_loop(tab, 0)

fun cl_order(i: int): int =
    if ieq(i, 0) then
        16
    else if ieq(i, 1) then
        17
    else if ieq(i, 2) then
        18
    else if ieq(i, 3) then
        0
    else if ieq(i, 4) then
        8
    else if ieq(i, 5) then
        7
    else if ieq(i, 6) then
        9
    else if ieq(i, 7) then
        6
    else if ieq(i, 8) then
        10
    else if ieq(i, 9) then
        5
    else if ieq(i, 10) then
        11
    else if ieq(i, 11) then
        4
    else if ieq(i, 12) then
        12
    else if ieq(i, 13) then
        3
    else if ieq(i, 14) then
        13
    else if ieq(i, 15) then
        2
    else if ieq(i, 16) then
        14
    else if ieq(i, 17) then
        1
    else
        15

fun read_cl_loop{c:nat}{n,i:nat | i <= n} .<n-i>. (
    src: !BufN(c),
    nb: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    ncl: int(n),
    i: int(i)
): void =
    if i >= ncl then
        ()
    else let
        val () = tab_set(tab, iadd(CLN, cl_order(i)), read_bits(src, nb, st, 3))
    in
        read_cl_loop(src, nb, st, tab, ncl, i + 1)
    end

fun read_cl{c:nat}(
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    ncl: int,
    i: int
): void = let
    val nn = nat_of(ncl)
    val ii = nat_of(i)
in
    if ii <= nn then
        read_cl_loop(src, n, st, tab, nn, ii)
    else
        ()
end

fun fill_rep_loop{r,k:nat | k <= r} .<r-k>. (
    tab: !BufN(16384),
    i: int,
    nlen: int,
    rep: int(r),
    v: int,
    k: int(k)
): int =
    if k >= rep then
        iadd(i, rep)
    else if ige(iadd(i, k), nlen) then
        ~1
    else let
        val () = tab_set(tab, iadd(LN, iadd(i, k)), v)
    in
        fill_rep_loop(tab, i, nlen, rep, v, k + 1)
    end

fun fill_rep(tab: !BufN(16384), i: int, nlen: int, rep: int, v: int, k: int): int = let
    val rr = nat_of(rep)
    val kk = nat_of(k)
in
    if kk <= rr then
        fill_rep_loop(tab, i, nlen, rr, v, kk)
    else
        iadd(i, rep)
end

datatype LenSym =
      LenBad
    | LenDirect
    | LenCopy
    | LenZero3
    | LenZero11

fun len_sym(s: int): LenSym =
    if ilt(s, 0) then
        LenBad()
    else if ile(s, 15) then
        LenDirect()
    else if ieq(s, 16) then
        LenCopy()
    else if ieq(s, 17) then
        LenZero3()
    else if ieq(s, 18) then
        LenZero11()
    else
        LenBad()

(* The cursor i only moves forward (by one, or by a repeat of at least 3) and
   stops at nlen, so nlen - i is the measure; the three functions share it. *)
fun read_lens_loop{c:nat}{nl,i:nat | i <= nl} .<nl-i,2>. (
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    nlen: int(nl),
    i: int(i),
    prev: int
): int =
    if i >= nlen then
        1
    else if is_on(st.err) then
        0
    else let
        val s = decode_huffman_symbol(src, n, st, tab, CC, CS)
    in
        case+ len_sym(s) of
        | LenBad() => 0
        | LenDirect() => let
                val () = tab_set(tab, iadd(LN, i), s)
            in
                read_lens_loop(src, n, st, tab, nlen, i + 1, s)
            end
        | LenCopy() => read_lens_code(src, n, st, tab, nlen, i, prev, s)
        | LenZero3() => read_lens_code(src, n, st, tab, nlen, i, prev, s)
        | LenZero11() => read_lens_code(src, n, st, tab, nlen, i, prev, s)
    end

and read_lens_code{c:nat}{nl,i:nat | i <= nl} .<nl-i,1>. (
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    nlen: int(nl),
    i: int(i),
    prev: int,
    s: int
): int =
    case+ len_sym(s) of
    | LenCopy() => let
            val rep = iadd(3, read_bits(src, n, st, 2))
        in
            read_rep(src, n, st, tab, nlen, i, rep, prev)
        end
    | LenZero3() => let
            val rep = iadd(3, read_bits(src, n, st, 3))
        in
            read_rep(src, n, st, tab, nlen, i, rep, 0)
        end
    | LenZero11() => let
            val rep = iadd(11, read_bits(src, n, st, 7))
        in
            read_rep(src, n, st, tab, nlen, i, rep, 0)
        end
    | LenDirect() => 0
    | LenBad() => 0

and read_rep{c:nat}{nl,i:nat | i <= nl} .<nl-i,0>. (
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    nlen: int(nl),
    i: int(i),
    rep: int,
    v: int
): int = let
    val j = airlock_int(fill_rep(tab, i, nlen, rep, v, 0))
in
    if j < 0 then
        0
    else if j <= i then
        0
    else if j > nlen then
        0
    else
        read_lens_loop(src, n, st, tab, nlen, j, v)
end

fun read_lens{c:nat}(
    src: !BufN(c),
    n: int,
    st: &BitS >> _,
    tab: !BufN(16384),
    nlen: int,
    i: int,
    prev: int
): int = let
    val nl = nat_of(nlen)
    val ii = nat_of(i)
in
    if ii <= nl then
        read_lens_loop(src, n, st, tab, nl, ii, prev)
    else
        1
end
