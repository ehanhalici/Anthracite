(* ---- the code tables of one inflate run ----
   lens holds the literal/length lengths and then the
   distance lengths of a block, cll the lengths of the code-length alphabet; the three codes
   (code-length cl, literal/length li, distance di; counts and symbols of each) are rebuilt for
   every block. *)
fun zero_lens_loop{n,i:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    lens: &(@[Len15][n]),
    n: int(n),
    i: int(i)
): void =
    if i >= n then
        ()
    else let
        val () = lens.[i] := 0
    in
        zero_lens_loop(lens, n, i + 1)
    end

(* Header fields of a block: 2, 3, 4, 5 and 7 bits with the bound the field's width gives. *)
prfn exp2_const_2(): EXP2(2, 4) = EXP2ind(EXP2ind(EXP2bas()))

prfn exp2_const_3(): EXP2(3, 8) = EXP2ind(exp2_const_2())

prfn exp2_const_4(): EXP2(4, 16) = EXP2ind(exp2_const_3())

prfn exp2_const_5(): EXP2(5, 32) = EXP2ind(exp2_const_4())

prfn exp2_const_7(): EXP2(7, 128) = EXP2ind(EXP2ind(exp2_const_5()))

fun read2{c:nat}(src: !BufN(c), st: &BitSOf(c)): [v:nat | v < 4] int(v) = let
    val (pf | @(p, v)) = read_bits(src, st, 2)
    prval () = exp2_isfun(pf, exp2_const_2())
in
    v
end

fun read3{c:nat}(src: !BufN(c), st: &BitSOf(c)): [v:nat | v < 8] int(v) = let
    val (pf | @(p, v)) = read_bits(src, st, 3)
    prval () = exp2_isfun(pf, exp2_const_3())
in
    v
end

fun read4{c:nat}(src: !BufN(c), st: &BitSOf(c)): [v:nat | v < 16] int(v) = let
    val (pf | @(p, v)) = read_bits(src, st, 4)
    prval () = exp2_isfun(pf, exp2_const_4())
in
    v
end

fun read5{c:nat}(src: !BufN(c), st: &BitSOf(c)): [v:nat | v < 32] int(v) = let
    val (pf | @(p, v)) = read_bits(src, st, 5)
    prval () = exp2_isfun(pf, exp2_const_5())
in
    v
end

fun read7{c:nat}(src: !BufN(c), st: &BitSOf(c)): [v:nat | v < 128] int(v) = let
    val (pf | @(p, v)) = read_bits(src, st, 7)
    prval () = exp2_isfun(pf, exp2_const_7())
in
    v
end

(* ---- the symbols of a compressed block ----
   One unit of the output budget is spent per symbol; every symbol appends at least one byte and the
   loop already stops past PNG_MAX_INFLATE_BYTES output bytes. *)
macdef PNG_INFLATE_SYMBOLS = 67117057

fun symloop_loop{c:nat}{r:nat} .<r,1>. (
    rem: int(r),
    src: !BufN(c),
    st: &BitSOf(c),
    lic: &CountsOf(288),
    lis: &SymsOf(288),
    dic: &CountsOf(32),
    dis: &SymsOf(32),
    dst: &Buf
): bool =
    if rem <= 0 then
        false
    else if buf_len(dst) > PNG_MAX_INFLATE_BYTES then
        false
    else if is_on(st.err) then
        false
    else let
        val s = huff_decode(src, st, lic, lis, 288)
    in
        if s < 0 then
            false
        else if s = 256 then
            true
        else if s < 256 then let
            val () = buf_push(dst, s)
        in
            symloop_loop(rem - 1, src, st, lic, lis, dic, dis, dst)
        end else
            sym_copy(rem, src, st, lic, lis, dic, dis, dst, s)
    end

and sym_copy{c:nat}{r:pos}{s:nat | 257 <= s; s <= 287} .<r,0>. (
    rem: int(r),
    src: !BufN(c),
    st: &BitSOf(c),
    lic: &CountsOf(288),
    lis: &SymsOf(288),
    dic: &CountsOf(32),
    dis: &SymsOf(32),
    dst: &Buf,
    s: int(s)
): bool = let
    val ln = length_of(src, st, s)
    val dc = huff_decode(src, st, dic, dis, 32)
    val dd = dist_of(src, st, dc)
in
    if copy_out(dst, dd, ln) then
        symloop_loop(rem - 1, src, st, lic, lis, dic, dis, dst)
    else
        false
end

fun symloop{c:nat}(
    src: !BufN(c),
    st: &BitSOf(c),
    lic: &CountsOf(288),
    lis: &SymsOf(288),
    dic: &CountsOf(32),
    dis: &SymsOf(32),
    dst: &Buf
): bool = symloop_loop(PNG_INFLATE_SYMBOLS, src, st, lic, lis, dic, dis, dst)

(* ---- fixed block ---- *)
fun set_fixed_loop{i:nat | i <= 288} .<288-i>. (lens: &(@[Len15][320]), i: int(i)): void =
    if i >= 288 then
        ()
    else let
        val () = lens.[i] := (
            if i < 144 then
                8
            else if i < 256 then
                9
            else if i < 280 then
                7
            else
                8
        )
    in
        set_fixed_loop(lens, i + 1)
    end

fun set_dist5_loop{i:nat | i <= 32} .<32-i>. (lens: &(@[Len15][320]), i: int(i)): void =
    if i >= 32 then
        ()
    else let
        val () = lens.[288 + i] := 5
    in
        set_dist5_loop(lens, i + 1)
    end

fun decode_fixed{c:nat}(
    src: !BufN(c),
    st: &BitSOf(c),
    lens: &(@[Len15][320]),
    lic: &CountsOf(288),
    lis: &SymsOf(288),
    dic: &CountsOf(32),
    dis: &SymsOf(32),
    dst: &Buf
): bool = let
    val () = set_fixed_loop(lens, 0)
    val () = set_dist5_loop(lens, 0)
    val () = huff_build(lens, lic, lis, 288, 0, 288)
    val () = huff_build(lens, dic, dis, 32, 288, 32)
in
    symloop(src, st, lic, lis, dic, dis, dst)
end

(* ---- dynamic block: the code lengths ---- *)

(* The order the code-length alphabet's lengths are stored in. *)
fun cl_order{i:nat | i < 19}(i: int(i)): [v:nat | v < 19] int(v) =
    if i = 0 then
        16
    else if i = 1 then
        17
    else if i = 2 then
        18
    else if i = 3 then
        0
    else if i = 4 then
        8
    else if i = 5 then
        7
    else if i = 6 then
        9
    else if i = 7 then
        6
    else if i = 8 then
        10
    else if i = 9 then
        5
    else if i = 10 then
        11
    else if i = 11 then
        4
    else if i = 12 then
        12
    else if i = 13 then
        3
    else if i = 14 then
        13
    else if i = 15 then
        2
    else if i = 16 then
        14
    else if i = 17 then
        1
    else
        15

fun read_cl_loop{c:nat}{n,i:nat | i <= n; n <= 19} .<n-i>. (
    src: !BufN(c),
    st: &BitSOf(c),
    cl_lens: &(@[Len15][19]),
    ncl: int(n),
    i: int(i)
): void =
    if i >= ncl then
        ()
    else let
        val v = read3(src, st)
        val () = cl_lens.[cl_order(i)] := v
    in
        read_cl_loop(src, st, cl_lens, ncl, i + 1)
    end

fun fill_lens_loop{nl:nat | nl <= SZ_MAX}{i,rep,k:nat | i + rep <= nl; k <= rep} .<rep-k>. (
    lens: &(@[Len15][nl]),
    i: int(i),
    rep: int(rep),
    v: Len15,
    k: int(k)
): void =
    if k >= rep then
        ()
    else let
        val () = lens.[i + k] := v
    in
        fill_lens_loop(lens, i, rep, v, k + 1)
    end

(* Reads the nlen lengths, from i on: a length 0..15, or a repeat of the previous one or of zeros.
   The cursor i only moves forward (by one, or by a repeat of at least 3) and stops at nlen, so nlen
   - i is the measure; the three functions share it. *)
fun read_lens_loop{c:nat}{nl,i:nat | i <= nl; nl <= 320} .<nl-i,2>. (
    src: !BufN(c),
    st: &BitSOf(c),
    lens: &(@[Len15][320]),
    clc: &CountsOf(19),
    cls: &SymsOf(19),
    nlen: int(nl),
    i: int(i),
    prev: Len15
): bool =
    if i >= nlen then
        true
    else if is_on(st.err) then
        false
    else let
        val s = huff_decode(src, st, clc, cls, 19)
    in
        if s < 0 then
            false
        else if s <= 15 then let
            val () = lens.[i] := s
        in
            read_lens_loop(src, st, lens, clc, cls, nlen, i + 1, s)
        end else
            read_lens_code(src, st, lens, clc, cls, nlen, i, prev, s)
    end

and read_lens_code{c:nat}{nl,i:nat | i <= nl; nl <= 320}{s:nat | 16 <= s; s <= 18} .<nl-i,1>. (
    src: !BufN(c),
    st: &BitSOf(c),
    lens: &(@[Len15][320]),
    clc: &CountsOf(19),
    cls: &SymsOf(19),
    nlen: int(nl),
    i: int(i),
    prev: Len15,
    s: int(s)
): bool =
    if s = 16 then let
        val rep = 3 + read2(src, st)
    in
        read_rep(src, st, lens, clc, cls, nlen, i, rep, prev)
    end else if s = 17 then let
        val rep = 3 + read3(src, st)
    in
        read_rep(src, st, lens, clc, cls, nlen, i, rep, 0)
    end else let
        val rep = 11 + read7(src, st)
    in
        read_rep(src, st, lens, clc, cls, nlen, i, rep, 0)
    end

and read_rep{c:nat}{nl,i:nat | i <= nl; nl <= 320}{rep:pos | rep <= 138} .<nl-i,0>. (
    src: !BufN(c),
    st: &BitSOf(c),
    lens: &(@[Len15][320]),
    clc: &CountsOf(19),
    cls: &SymsOf(19),
    nlen: int(nl),
    i: int(i),
    rep: int(rep),
    v: Len15
): bool =
    if i + rep > nlen then
        false
    else let
        val () = fill_lens_loop(lens, i, rep, v, 0)
    in
        read_lens_loop(src, st, lens, clc, cls, nlen, i + rep, v)
    end

(* ---- dynamic block ---- *)
fun decode_dyn{c:nat}(
    src: !BufN(c),
    st: &BitSOf(c),
    lens: &(@[Len15][320]),
    cll: &(@[Len15][19]),
    clc: &CountsOf(19),
    cls: &SymsOf(19),
    lic: &CountsOf(288),
    lis: &SymsOf(288),
    dic: &CountsOf(32),
    dis: &SymsOf(32),
    dst: &Buf
): bool = let
    val hlit = 257 + read5(src, st)
    val hdist = 1 + read5(src, st)
    val hclen = 4 + read4(src, st)
    val () = zero_lens_loop(cll, 19, 0)
    val () = read_cl_loop(src, st, cll, hclen, 0)
    val () = huff_build(cll, clc, cls, 19, 0, 19)
in
    if read_lens_loop(src, st, lens, clc, cls, hlit + hdist, 0, 0) then let
        val () = huff_build(lens, lic, lis, 288, 0, hlit)
        val () = huff_build(lens, dic, dis, 32, hlit, hdist)
    in
        symloop(src, st, lic, lis, dic, dis, dst)
    end else
        false
end

(* ---- stored block ----
   The window is dropped (its whole bytes are lost with it, as they always were), the length and its
   complement follow at the stream position, then the bytes. *)
fun decode_stored{c:nat}(src: !BufN(c), st: &BitSOf(c), dst: &Buf): bool = let
    val () = st.acc := 0
    val () = st.nb := 0
    val p = st.p
    val n = st.n
in
    if p + 4 > n then
        false
    else let
        val ln = bufn_get(src, p) + 256 * bufn_get(src, p + 1)
        val nlen = bufn_get(src, p + 2) + 256 * bufn_get(src, p + 3)
    in
        if ln + nlen <> 65535 then
            false
        else if p + 4 + ln > n then
            false
        else let
            val () = buf_append_range(dst, src, p + 4, ln)
            val () = st.p := p + 4 + ln
        in
            true
        end
    end
end

(* ---- the blocks ----
   Every finished block consumes at least ten input bits, so the number of blocks is below the input
   length in bytes: that length plus one bounds it. *)
fun blocks_loop{c:nat}{r:nat} .<r>. (
    rem: int(r),
    src: !BufN(c),
    st: &BitSOf(c),
    lens: &(@[Len15][320]),
    cll: &(@[Len15][19]),
    clc: &CountsOf(19),
    cls: &SymsOf(19),
    lic: &CountsOf(288),
    lis: &SymsOf(288),
    dic: &CountsOf(32),
    dis: &SymsOf(32),
    dst: &Buf
): bool =
    if rem <= 0 then
        false
    else if is_on(st.err) then
        false
    else let
        val fin = read_one_bit(src, st)
        val ty = read2(src, st)
        val ok: bool =
            if ty = 0 then
                decode_stored(src, st, dst)
            else if ty = 1 then
                decode_fixed(src, st, lens, lic, lis, dic, dis, dst)
            else if ty = 2 then
                decode_dyn(src, st, lens, cll, clc, cls, lic, lis, dic, dis, dst)
            else
                false
    in
        if ok then (
            if fin = 1 then
                true
            else
                blocks_loop(rem - 1, src, st, lens, cll, clc, cls, lic, lis, dic, dis, dst)
        ) else
            false
    end

(* The tables live on the stack for the whole stream: about 24 KB. *)
fun blocks{c:nat}(src: !BufN(c), st: &BitSOf(c), dst: &Buf): bool = let
    var lens: @[Len15][320]
    var cll: @[Len15][19]
    var clc: @[CountOf(19)][16]
    var cls: @[SymOf(19)][304]
    var lic: @[CountOf(288)][16]
    var lis: @[SymOf(288)][4608]
    var dic: @[CountOf(32)][16]
    var dis: @[SymOf(32)][512]
    val () = array_initize_elt<Len15>(lens, i2sz(320), 0)
    val () = array_initize_elt<Len15>(cll, i2sz(19), 0)
    val () = huff_init(clc, cls, 19)
    val () = huff_init(lic, lis, 288)
    val () = huff_init(dic, dis, 32)
    val rem = st.n + 1
in
    blocks_loop(rem, src, st, lens, cll, clc, cls, lic, lis, dic, dis, dst)
end

(* The zlib stream of n >= 3 bytes: the deflate method, an optional dictionary id skipped, then the
   blocks. The checksum is not read. *)
fun inflate{c:nat}{m:nat | 3 <= m; m <= c; m <= SZ_MAX}(
    src: !BufN(c),
    n: int(m),
    dst: &Buf
): bool = let
    val cmf = bufn_get(src, 0)
    val flg = bufn_get(src, 1)
    var st: BitSOf(c) = @{
        p = (if (flg / 32) % 2 = 1 then 6 else 2),
        n = n,
        nb = 0,
        acc = 0,
        err = Off
    }
in
    if cmf % 16 <> 8 then
        false
    else
        blocks(src, st, dst)
end
