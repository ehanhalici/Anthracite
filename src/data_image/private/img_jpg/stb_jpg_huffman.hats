#ifndef ANTHRACITE_STB_JPG_HUFFMAN_HATS
#define ANTHRACITE_STB_JPG_HUFFMAN_HATS

(* The Huffman tables live in four typed arrays with eight slots each: the DC
   tables 0..3 in slots 0..3, the AC tables 0..3 in slots 4..7. Per slot:
   - fast: 512 lookahead entries, the symbol index of the code that the next
     9 bits start with, or 255 for a longer (or no) code;
   - syms: 257 symbol entries, the code length (0 ends the list) and the
     symbol value;
   - lims: 18 entries for the codes longer than 9 bits, per length j the
     largest code (left-aligned to 16 bits, exclusive) and the offset from a
     code of length j to its symbol index.
   The fast AC table (one per AC table) packs a short code and its value:
   s bits in all (0: no entry), the zero run and the coefficient. Slots that
   no DHT defined read as zeros: a code of length 0 with symbol 0. *)
typedef HuffSlot = [t:nat | t < 8] int(t)
typedef FastEnt = [k:nat | k < 256] int(k)
typedef HuffLen = [l:nat | l <= 16] int(l)

typedef HuffSym = @{
    size = HuffLen,
    sym = JpgByte
}

typedef HuffLim = @{
    maxcode = I32,
    delta = I32
}

typedef JpgCoef8 = [v:int | ~128 <= v; v <= 127] int(v)

typedef FastAc = @{
    s = JpgNibble,
    run = JpgNibble,
    cf = JpgCoef8
}

typedef HuffFast = @[FastEnt][4096]
typedef HuffSyms = @[HuffSym][2056]
typedef HuffLims = @[HuffLim][144]
typedef FastAcTab = @[FastAc][2048]

fun huff_tables_init(
    hf: &HuffFast? >> HuffFast,
    hs: &HuffSyms? >> HuffSyms,
    hl: &HuffLims? >> HuffLims,
    fac: &FastAcTab? >> FastAcTab
): void = let
    val () = array_initize_elt<FastEnt>(hf, i2sz(4096), 0)
    val () = array_initize_elt<HuffSym>(hs, i2sz(2056), @{size = 0, sym = 0})
    val () = array_initize_elt<HuffLim>(hl, i2sz(144), @{maxcode = 0, delta = 0})
in
    array_initize_elt<FastAc>(fac, i2sz(2048), @{s = 0, run = 0, cf = 0})
end

(* The 32-bit code buffer is an unsigned bit window: shifts by a count below
   32 (the C shift is defined there). *)
fun ushl{k:nat | k < 32}(u: uint, k: int(k)): uint = g0uint_lsl_uint(u, k)

fun ushr{k:nat | k < 32}(u: uint, k: int(k)): uint = g0uint_lsr_uint(u, k)

fun ubyte(b: JpgByte): uint = g0int2uint_int_uint(b)

fun uint_bits(u: uint): int = g0uint2int_uint_int(u)

(* A bit shift of a signed value (its two's complement bits). *)
fun shl_int{k:nat | k < 32}(a: int, k: int(k)): int =
    g0uint2int_uint_int(g0uint_lsl_uint(g0int2uint_int_uint(a), k))

(* The bit reader over an input of n bytes: the stream position never passes the
   end of the input. code_bits bits are held, left-aligned in code_buf (the
   bits below them are zero). *)
typedef JpgBits(n:int) = @{
    code_buf = uint,
    code_bits = [b:nat | b <= 32] int(b),
    marker = int,
    nomore = int,
    src_pos = [p:nat | p <= n] int(p)
}

fun bitstream_init{n,p:nat | p <= n}(p0: int(p)): JpgBits(n) =
    @{code_buf = 0u, code_bits = 0, marker = JPG_MARK_NONE, nomore = 0, src_pos = p0}

typedef MarkerRead(lo:int,n:int) = @{
    pos = [p:nat | lo <= p; p <= n] int(p),
    mark = int
}

(* Scan forward over 0xFF fill bytes: the cursor strictly increases towards
   nsrc, so nsrc - pos is the measure. *)
fun skip_ff_bytes{c:nat}{n:jpg_len}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    pos: int(p)
): MarkerRead(p, n) =
    if pos >= nsrc then
        @{pos = pos, mark = JPG_MARK_NONE}
    else let
        val c = src_byte(src, pos)
    in
        if c = 255 then
            skip_ff_bytes(src, nsrc, pos + 1)
        else
            @{pos = pos + 1, mark = c}
    end

(* One byte into a window of cb <= 24 bits: it lands right below them. *)
fun grow_buffer_put{n:nat}{b:nat | b <= 24}(
    bst: &JpgBits(n) >> _,
    cb: int(b),
    v: JpgByte
): void = let
    val () = bst.code_buf := g0uint_lor_uint(bst.code_buf, ushl(ubyte(v), 24 - cb))
in
    bst.code_bits := cb + 8
end

fun grow_buffer_escaped{n:jpg_len}{c:nat}{b:nat | b <= 24}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    cb: int(b)
): void = let
    val res = skip_ff_bytes(src, nsrc, bst.src_pos)
    val () = bst.src_pos := res.pos
in
    if res.mark <> 0 then let
        val () = bst.marker := res.mark
        and () = bst.nomore := 1
    in
        ()
    end else
        grow_buffer_put{n}(bst, cb, 255)
end

fun grow_buffer_byte{n:jpg_len}{c:nat}{b:nat | b <= 24}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    cb: int(b)
): void = let
    val pos = bst.src_pos
in
    if bst.nomore <> 0 then
        ()
    else if pos >= nsrc then
        bst.nomore := 1
    else let
        val b0 = src_byte(src, pos)
        val () = bst.src_pos := pos + 1
    in
        if b0 <> 255 then
            grow_buffer_put{n}(bst, cb, b0)
        else
            grow_buffer_escaped(src, nsrc, bst, cb)
    end
end

(* Each byte read adds 8 bits or ends the stream, so from 0..24 held bits at
   most four reads fill the window. *)
fun grow_buffer_loop{n:jpg_len}{c:nat}{k:nat} .<k>. (
    k: int(k),
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
): void =
    if k <= 0 then
        ()
    else let
        val cb = bst.code_bits
    in
        if cb > 24 then
            ()
        else if bst.nomore <> 0 then
            ()
        else let
            val () = grow_buffer_byte(src, nsrc, bst, cb)
        in
            grow_buffer_loop(k - 1, src, nsrc, bst)
        end
    end

fun grow_buffer{n:jpg_len}{c:nat}(src: !BufN(c), nsrc: int(n), bst: &JpgBits(n) >> _): void =
    grow_buffer_loop(4, src, nsrc, bst)

(* The next nb bits as a signed value (the JPEG extend rule): the top bit set
   gives the bits as they are, clear gives bits - (2^nb - 1), formed in the
   unsigned window. 0 when the stream ends first. *)
fun extend_receive{n:jpg_len}{c:nat}{nb:int | 1 <= nb; nb <= 15}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    nb: int(nb)
): int = let
    val () =
        if bst.code_bits < nb then
            grow_buffer(src, nsrc, bst)
        else
            ()
    val cb = bst.code_bits
in
    if cb < nb then
        0
    else let
        val u = bst.code_buf
        val k = ushr(u, 32 - nb)
        val () = bst.code_buf := ushl(u, nb)
        val () = bst.code_bits := cb - nb
    in
        if u >= 2147483648u then
            uint_bits(k)
        else
            uint_bits(k + ushl(4294967295u, nb) + 1u)
    end
end

fun get_bits{n:jpg_len}{c:nat}{nb:int | 1 <= nb; nb <= 14}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    nb: int(nb)
): int = let
    val () =
        if bst.code_bits < nb then
            grow_buffer(src, nsrc, bst)
        else
            ()
    val cb = bst.code_bits
in
    if cb < nb then
        0
    else let
        val u = bst.code_buf
        val () = bst.code_buf := ushl(u, nb)
        val () = bst.code_bits := cb - nb
    in
        uint_bits(ushr(u, 32 - nb))
    end
end

fun get_bit{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
): [b:nat | b <= 1] int(b) = let
    val () =
        if bst.code_bits < 1 then
            grow_buffer(src, nsrc, bst)
        else
            ()
    val cb = bst.code_bits
in
    if cb < 1 then
        0
    else let
        val u = bst.code_buf
        val () = bst.code_buf := ushl(u, 1)
        val () = bst.code_bits := cb - 1
    in
        if u >= 2147483648u then 1 else 0
    end
end

(* A decoded symbol, or ~1 for a code the table does not hold (or a stream
   that ended inside it). *)
typedef HuffRead = [s:int | ~1 <= s; s < 256] int(s)

(* Code lengths 10..16 (the fast table covers shorter ones); 17 means none. *)
fun huff_slow_step{t:nat | t < 8}{k:int | 10 <= k; k <= 17} .<17-k>. (
    hl: &HuffLims,
    slot: int(t),
    temp: int,
    k: int(k)
): [r:int | 10 <= r; r <= 17] int(r) =
    if k >= 17 then
        17
    else if temp < (hl.[18 * slot + k]).maxcode then
        k
    else
        huff_slow_step(hl, slot, temp, k + 1)

fun huff_decode_slow{n:nat}{t:nat | t < 8}(
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    bst: &JpgBits(n) >> _
): HuffRead = let
    val u = bst.code_buf
    val cb = bst.code_bits
    val k = huff_slow_step(hl, slot, uint_bits(ushr(u, 16)), 10)
in
    if k = 17 then
        ~1
    else if k > cb then
        ~1
    else let
        val c = iadd(uint_bits(ushr(u, 32 - k)), (hl.[18 * slot + k]).delta)
    in
        if c < 0 orelse c >= 256 then
            ~1
        else let
            val () = bst.code_bits := cb - k
            val () = bst.code_buf := ushl(u, k)
        in
            (hs.[257 * slot + mask8(c)]).sym
        end
    end
end

(* The 9 bits at the top of the window: the lookahead index. *)
fun huff_peek9(u: uint): [k:nat | k < 512] int(k) = mask9(uint_bits(ushr(u, 23)))

fun huff_decode{n:jpg_len}{c:nat}{t:nat | t < 8}(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    bst: &JpgBits(n) >> _
): HuffRead = let
    val () =
        if bst.code_bits < 16 then
            grow_buffer(src, nsrc, bst)
        else
            ()
    val u = bst.code_buf
    val k = hf.[512 * slot + huff_peek9(u)]
in
    if k < 255 then let
        val e = hs.[257 * slot + k]
        val s = e.size
        val cb = bst.code_bits
    in
        if s > cb then
            ~1
        else let
            val () = bst.code_buf := ushl(u, s)
            val () = bst.code_bits := cb - s
        in
            e.sym
        end
    end else
        huff_decode_slow{n}(hs, hl, slot, bst)
end

(* ---- building a table from a DHT segment ---- *)
fun huff_size_put{t:nat | t < 8}{k:nat | k <= 256}(
    hs: &HuffSyms,
    slot: int(t),
    k: int(k),
    sz: HuffLen
): void = let
    val i = 257 * slot + k
    val e = hs.[i]
in
    hs.[i] := @{size = sz, sym = e.sym}
end

fun huff_sym_put{t:nat | t < 8}{k:nat | k < 256}(
    hs: &HuffSyms,
    slot: int(t),
    k: int(k),
    v: JpgByte
): void = let
    val i = 257 * slot + k
    val e = hs.[i]
in
    hs.[i] := @{size = e.size, sym = v}
end

fun fill_size_loop{t:nat | t < 8}{c,k:nat | k + c <= 256} .<c>. (
    hs: &HuffSyms,
    slot: int(t),
    sz: HuffLen,
    count: int(c),
    k: int(k)
): void =
    if count <= 0 then
        ()
    else let
        val () = huff_size_put(hs, slot, k, sz)
    in
        fill_size_loop(hs, slot, sz, count - 1, k + 1)
    end

(* The code lengths of the 16 counts at soff, listed in order and ended by a
   0; the number of codes, or ~1 when the counts add up to more than 256 (a
   corrupt DHT: the table is refused). *)
fun build_huff_sizes
    {c:nat}
    {t:nat | t < 8}
    {s,i,k:nat | i <= 16; s + 16 <= JPG_READ_MAX; k <= 256}
    .<16-i>.
(
    hs: &HuffSyms,
    slot: int(t),
    src: !BufN(c),
    soff: int(s),
    i: int(i),
    k: int(k)
): [r:int | r == ~1 || (0 <= r && r <= 256)] int(r) =
    if i >= 16 then let
        val () = huff_size_put(hs, slot, k, 0)
    in
        k
    end else let
        val cnt = src_byte(src, soff + i)
    in
        if k + cnt > JPG_HUFF_SYMBOLS then
            ~1
        else let
            val () = fill_size_loop(hs, slot, i + 1, cnt, k)
        in
            build_huff_sizes(hs, slot, src, soff, i + 1, k + cnt)
        end
    end

(* The codes are assigned in the 16-bit code space: a code of length j covers
   2^(16 - j) of it, and S, the space used so far, is the next code of length
   j shifted to 16 bits. The space of k codes is at most 2^15 * k. *)
fun len_unit{j:int | 1 <= j; j <= 16}(
    j: int(j)
): [u:int | 1 <= u; u <= 32768; j > 9 || u >= 128] int(u) =
    if j = 1 then
        32768
    else if j = 2 then
        16384
    else if j = 3 then
        8192
    else if j = 4 then
        4096
    else if j = 5 then
        2048
    else if j = 6 then
        1024
    else if j = 7 then
        512
    else if j = 8 then
        256
    else if j = 9 then
        128
    else if j = 10 then
        64
    else if j = 11 then
        32
    else if j = 12 then
        16
    else if j = 13 then
        8
    else if j = 14 then
        4
    else if j = 15 then
        2
    else
        1

(* The next code of length j: the space used so far over 2^(16 - j). *)
fun len_first_code{j:int | 1 <= j; j <= 16}{s:nat}(j: int(j), s: int(s)): [q:nat | q <= s] int(q) =
    if j = 1 then
        s / 32768
    else if j = 2 then
        s / 16384
    else if j = 3 then
        s / 8192
    else if j = 4 then
        s / 4096
    else if j = 5 then
        s / 2048
    else if j = 6 then
        s / 1024
    else if j = 7 then
        s / 512
    else if j = 8 then
        s / 256
    else if j = 9 then
        s / 128
    else if j = 10 then
        s / 64
    else if j = 11 then
        s / 32
    else if j = 12 then
        s / 16
    else if j = 13 then
        s / 8
    else if j = 14 then
        s / 4
    else if j = 15 then
        s / 2
    else
        s

(* The count lookahead entries from base on (wrapping at 512) get sym; they
   are distinct, so the order of the writes does not matter. *)
fun fill_fast_entries{t:nat | t < 8}{b:nat | b <= 65536}{m,i:nat | i <= m; m <= 256} .<m-i>. (
    hf: &HuffFast,
    slot: int(t),
    sym: FastEnt,
    base: int(b),
    count: int(m),
    i: int(i)
): void =
    if i >= count then
        ()
    else let
        val () = hf.[512 * slot + (base + i) % 512] := sym
    in
        fill_fast_entries(hf, slot, sym, base, count, i + 1)
    end

fun init_fast_table{t:nat | t < 8}{i:nat | i <= 512} .<512-i>. (
    hf: &HuffFast,
    slot: int(t),
    i: int(i)
): void =
    if i >= 512 then
        ()
    else let
        val () = hf.[512 * slot + i] := 255
    in
        init_fast_table(hf, slot, i + 1)
    end

(* The codes of length j, from symbol k on (the lengths are listed in
   increasing order, so they are the run of entries of length j). A code of
   at most 9 bits also fills its lookahead entries: the code shifted to 9
   bits is s / 128, and it covers 2^(9 - j) = u / 128 of them. *)
fun build_codes_len
    {t:nat | t < 8}
    {j:int | 1 <= j; j <= 16}
    {u:int | 1 <= u; u <= 32768; j > 9 || u >= 128}
    {k,s:nat | k <= 256; s <= 32768 * k}
    .<256-k>.
(
    hf: &HuffFast,
    hs: &HuffSyms,
    slot: int(t),
    j: int(j),
    u: int(u),
    s: int(s),
    k: int(k)
): [k2,s2:nat | k <= k2; k2 <= 256; s2 <= 32768 * k2] @(int(k2), int(s2)) =
    if k >= 256 then
        @(k, s)
    else if (hs.[257 * slot + k]).size = j then let
        val () =
            if j <= 9 then
                fill_fast_entries(hf, slot, k, s / 128, u / 128, 0)
            else
                ()
    in
        build_codes_len(hf, hs, slot, j, u, s + u, k + 1)
    end else
        @(k, s)

(* Lengths j..16: per length, the offset from a code to its symbol index and
   the end of its codes left-aligned to 16 bits; then the sentinel of
   length 17. *)
fun build_huff_codes_loop
    {t:nat | t < 8}
    {j:int | 1 <= j; j <= 17}
    {k,s:nat | k <= 256; s <= 32768 * k}
    .<17-j>.
(hf: &HuffFast, hs: &HuffSyms, hl: &HuffLims, slot: int(t), j: int(j), k: int(k), s: int(s)): void =
    if j >= 17 then let
        val i = 18 * slot + 17
        val e = hl.[i]
    in
        hl.[i] := @{maxcode = 2147483647, delta = e.delta}
    end else let
        val delta = k - len_first_code(j, s)
        val @(k2, s2) = build_codes_len(hf, hs, slot, j, len_unit(j), s, k)
        val () = hl.[18 * slot + j] := @{maxcode = s2, delta = delta}
    in
        build_huff_codes_loop(hf, hs, hl, slot, j + 1, k2, s2)
    end

(* A table holds at most 256 codes; more is a corrupt DHT and the table is
   refused (~1). *)
fun build_huffman_table{c:nat}{t:nat | t < 8}{s:nat | s + 16 <= JPG_READ_MAX}(
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    src: !BufN(c),
    soff: int(s)
): [k:int | ~1 <= k; k <= 256] int(k) = let
    val nsymbols = build_huff_sizes(hs, slot, src, soff, 0, 0)
in
    if nsymbols < 0 then
        ~1
    else let
        val () = init_fast_table(hf, slot, 0)
        val () = build_huff_codes_loop(hf, hs, hl, slot, 1, 0, 0)
    in
        nsymbols
    end
end

(* ---- the fast AC table ----
   The lookahead index x shifted left by len bits, kept to 9 bits. *)
fun fast_ac_shift9{x:nat | x < 512}{l:nat} .<l>. (x: int(x), l: int(l)): [y:nat | y < 512] int(y) =
    if l <= 0 then
        x
    else
        fast_ac_shift9((2 * x) % 512, l - 1)

(* x shifted right by r bits. *)
fun fast_ac_halve{x:nat | x < 512}{r:nat} .<r>. (x: int(x), r: int(r)): [y:nat | y < 512] int(y) =
    if r <= 0 then x else fast_ac_halve(x / 2, r - 1)

(* 2^m for a value width of 1..9 bits. *)
fun fast_ac_pow2{m:int | 1 <= m; m <= 9}(m: int(m)): [w:int | 2 <= w; w <= 512] int(w) =
    if m = 1 then
        2
    else if m = 2 then
        4
    else if m = 3 then
        8
    else if m = 4 then
        16
    else if m = 5 then
        32
    else if m = 6 then
        64
    else if m = 7 then
        128
    else if m = 8 then
        256
    else
        512

(* The value of the magbits bits that follow a code of length len in the
   lookahead index i, extended to a signed coefficient (len + magbits <= 9):
   below half its range it is v - (2^magbits - 1). *)
fun fast_ac_value{i:nat | i < 512}{l,m:nat | 1 <= m; l + m <= 9}(
    i: int(i),
    len: int(l),
    magbits: int(m)
): [v:int | ~511 <= v; v < 512] int(v) = let
    val v = fast_ac_halve(fast_ac_shift9(i, len), 9 - magbits)
    val w = fast_ac_pow2(magbits)
in
    if v < w / 2 then v - w + 1 else v
end

fun fast_ac_one{a:nat | a < 4}{i:nat | i < 512}(
    fac: &FastAcTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    a: int(a),
    i: int(i)
): void = let
    val slot = 4 + a
    val fast = hf.[512 * slot + i]
    val () = fac.[512 * a + i] := @{s = 0, run = 0, cf = 0}
in
    if fast < 255 then let
        val e = hs.[257 * slot + fast]
        val rs = e.sym
        val run = rs / 16
        val magbits = rs % 16
        val len = e.size
    in
        if magbits = 0 then
            ()
        else if len + magbits > 9 then
            ()
        else let
            val k1 = fast_ac_value(i, len, magbits)
        in
            if k1 < ~128 then
                ()
            else if k1 > 127 then
                ()
            else
                fac.[512 * a + i] := @{s = len + magbits, run = run, cf = k1}
        end
    end else
        ()
end

fun build_fast_ac_loop{a:nat | a < 4}{i:nat | i <= 512} .<512-i>. (
    fac: &FastAcTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    a: int(a),
    i: int(i)
): void =
    if i >= 512 then
        ()
    else let
        val () = fast_ac_one(fac, hf, hs, a, i)
    in
        build_fast_ac_loop(fac, hf, hs, a, i + 1)
    end

fun build_fast_ac(fac: &FastAcTab, hf: &HuffFast, hs: &HuffSyms, a: JpgSel): void =
    build_fast_ac_loop(fac, hf, hs, a, 0)

#endif
