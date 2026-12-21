#ifndef ANTHRACITE_STB_JPG_HUFFMAN_HATS
#define ANTHRACITE_STB_JPG_HUFFMAN_HATS

(* The Huffman tables live in four typed arrays with eight slots each: the DC
   tables 0..3 in slots 0..3, the AC tables 0..3 in slots 4..7. Per slot:
   - fast: 512 lookahead entries: for the code of len <= 9 bits that the
     next 9 bits start with, 256 * len plus its symbol index; JPG_FAST_NONE
     for a longer (or no) code;
   - syms: 257 symbol entries, the code length (0 ends the list) and the
     symbol value;
   - lims: 18 entries for the codes longer than 9 bits, per length j the
     largest code (left-aligned to 16 bits, exclusive) and the offset from a
     code of length j to its symbol index.
   The fast AC table (one per AC table) packs a short code and its value:
   s bits in all (0: no entry), the zero run and the coefficient. Slots that
   no DHT defined read as zeros: a code of length 0 with symbol 0. *)
typedef HuffSlot = [t:nat | t < 8] int(t)

macdef JPG_FAST_NONE = 2560

typedef FastEnt = [v:nat | v <= 2560] int(v)
typedef HuffLen = [l:nat | l <= 16] int(l)

typedef HuffSym = @{
    size = HuffLen,
    sym = JpgByte
}

(* delta = k - (first code of length j): k <= 256 symbols, the first code
   at most the code space 2^15 * 256 used before it. *)
typedef HuffDelta = [d:int | ~8388608 <= d; d <= 256] int(d)

typedef HuffLim = @{
    maxcode = Nat,
    delta = HuffDelta
}

typedef JpgCoef8 = [v:int | ~128 <= v; v <= 127] int(v)

typedef FastAc = @{
    s = [s:nat | s <= 9] int(s),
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
):<!ntm,!wrt> void = let
    val () = array_initize_elt<FastEnt>(hf, i2sz(4096), 0)
    val () = array_initize_elt<HuffSym>(hs, i2sz(2056), @{size = 0, sym = 0})
    val () = array_initize_elt<HuffLim>(hl, i2sz(144), @{maxcode = 0, delta = 0})
in
    array_initize_elt<FastAc>(fac, i2sz(2048), @{s = 0, run = 0, cf = 0})
end

(* ---- powers of two ----
   The bit window below reads n bits by multiplying with 2^n: the value 2^n
   comes with the prelude's EXP2 proof, which the window's bounds rest on. *)
prfn exp2_add8{n,p:nat}(pf: EXP2(n, p)): EXP2(n + 8, 256 * p) =
    EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(pf))))))))

prfn jpg_exp2_8(): EXP2(8, 256) = exp2_add8(EXP2bas())

prfn jpg_exp2_14(): EXP2(14, 16384) =
    EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(jpg_exp2_8()))))))

prfn jpg_exp2_15(): EXP2(15, 32768) = EXP2ind(jpg_exp2_14())

prfn jpg_exp2_16(): EXP2(16, 65536) = exp2_add8(jpg_exp2_8())

prfn jpg_exp2_24(): EXP2(24, 16777216) = exp2_add8(jpg_exp2_16())

(* 2^(a + b) = 2^a * 2^b. *)
propdef EXP2_MUL(a:int,b:int,x:int,y:int) = (EXP2(a + b, x * y), MUL(x, y, x * y))

prfn exp2_mul{a,b:nat}{x,y:int}(pa: EXP2(a, x), pb: EXP2(b, y)): EXP2_MUL(a, b, x, y) = let
    prval pm = mul_make{x,y}()
in
    sif a <= b then
        (exp2_muladd(pa, pb, pm), pm)
    else
        (exp2_muladd(pb, pa, mul_commute(pm)), pm)
end

(* 2^(a + b) over 2^a: the factor 2^b. *)
propdef EXP2_DIV(b:int,x:int,s:int) = [y:int] (EXP2(b, y), MUL(x, y, s))

prfn exp2_split{a,b:nat}{s,x:int}(ps: EXP2(a + b, s), pa: EXP2(a, x)): EXP2_DIV(b, x, s) = let
    prval [y:int] pb = exp2_istot{b}()
    prval (pe, pm) = exp2_mul(pa, pb)
    prval () = exp2_isfun(pe, ps)
in
    (pb, pm)
end

(* x <= t gives x * p <= t * p for p >= 0. *)
prfn mul_le_const{t:int}{x,p,y:int | x <= t; p >= 0}(pf: MUL(x, p, y)): [y <= t * p] void = let
    prval pd = mul_make{t - x,p}()
    prval () = mul_nat_nat_nat(pd)
    prval () = mul_isfun(mul_distribute2(pf, pd), mul_make{t,p}())
in
end

(* A multiple of g below r * g is at most (r - 1) * g. *)
prfn mul_lt{w,r,g,z,b:int | g > 0; z < b}(p: MUL(w, g, z), q: MUL(r, g, b)): [z + g <= b] void = let
    prval pe = mul_distribute2(mul_distribute2(p, mul_negate(q)), mul_make{1,g}())
in
    sif w - r + 1 <= 0 then let
        prval () = mul_isfun(pe, mul_make{w - r + 1,g}())
        prval () = mul_lte_gte_lte{w - r + 1,g}()
    in
    end else
        mul_pos_pos_pos(pe)
end

(* 256 * (t * p) = (256 * t) * p. *)
prfn mul_scale256{t,p,x:int}(pfx: MUL(t, p, x)): MUL(256 * t, p, 256 * x) = let
    prval pm = mul_make{256 * t,p}()
    prval () = mul_is_associative(mul_make{256,t}(), pfx, pm, mul_make{256,x}())
in
    pm
end

(* With q * p = s: (v * q) * p = v * s. *)
prfn mul_assoc_const{v,q,p,s:int}(pfs: MUL(q, p, s)): MUL(v * q, p, v * s) = let
    prval pm = mul_make{v * q,p}()
    prval () = mul_is_associative(mul_make{v,q}(), pfs, pm, mul_make{v,s}())
in
    pm
end

fn jpg_pow2{n:nat | n <= 15}(n: int(n)):<> [p:int] (EXP2(n, p) | int(p)) =
    if n = 0 then
        (EXP2bas() | 1)
    else if n = 1 then
        (EXP2ind(EXP2bas()) | 2)
    else if n = 2 then
        (EXP2ind(EXP2ind(EXP2bas())) | 4)
    else if n = 3 then
        (EXP2ind(EXP2ind(EXP2ind(EXP2bas()))) | 8)
    else if n = 4 then
        (EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas())))) | 16)
    else if n = 5 then
        (EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas()))))) | 32)
    else if n = 6 then
        (EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas())))))) | 64)
    else if n = 7 then
        (EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas()))))))) | 128)
    else if n = 8 then
        (exp2_add8(EXP2bas()) | 256)
    else if n = 9 then
        (exp2_add8(EXP2ind(EXP2bas())) | 512)
    else if n = 10 then
        (exp2_add8(EXP2ind(EXP2ind(EXP2bas()))) | 1024)
    else if n = 11 then
        (exp2_add8(EXP2ind(EXP2ind(EXP2ind(EXP2bas())))) | 2048)
    else if n = 12 then
        (exp2_add8(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas()))))) | 4096)
    else if n = 13 then
        (exp2_add8(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas())))))) | 8192)
    else if n = 14 then
        (exp2_add8(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas()))))))) | 16384)
    else
        (
            exp2_add8(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2ind(EXP2bas())))))))) |
            32768
        )

(* ---- the bit window ----
   MSB first: the k bits held (k <= 24) are the top bits of a 24-bit window l,
   the bits below them zero. g = 2^(24 - k) is the weight of the lowest bit
   held: l = h * g for the value h of the bits held, and l + g <= 2^24 says
   h < 2^k. A byte goes in right below the bits held while k <= 16. *)
typedef JpgWin =
    [k,g,h,l:int | 0 <= k; k <= 24; 0 <= l; l + g <= 16777216] (
        EXP2(24 - k, g), MUL(h, g, l) | @{k = int(k), g = int(g), l = int(l)}
    )

fn win_empty():<> JpgWin = (jpg_exp2_24(), mul_make{0,16777216}() | @{k = 0, g = 16777216, l = 0})

fn win_make{k:nat | k <= 24}{g,h,l:int | 0 <= l; l + g <= 16777216}(
    pfg: EXP2(24 - k, g), pfm: MUL(h, g, l) | k: int(k),
    g: int(g),
    l: int(l)
):<> JpgWin = (pfg, pfm | @{k = k, g = g, l = l})

fn win_bits(w: JpgWin):<> [k:nat | k <= 24] int(k) = let
    val (_, _ | r) = w
in
    r.k
end

(* The top 16 bits of the window (a / 256), and a / 65536. *)
fn win_hi16{a:nat | a < 16777216}(
    a: int(a)
):<> [t:int | 0 <= t; 256 * t <= a; a < 256 * t + 256] int(t) = a / 256

fn win_div65536{a:nat}(
    a: int(a)
):<> [q:int | 0 <= q; 65536 * q <= a; a < 65536 * q + 65536] int(q) = a / 65536

(* The value of n <= 15 bits of a window holding k >= n bits, and the window
   after them. Reading n bits: with l = 256 * t + lo, x = t * 2^n = 65536 * v + m and
   y = lo * 2^n, the window times 2^n is 2^24 * v + (256 * m + y): v is the
   value of the n bits and 256 * m + y the window after them. m is a multiple
   of 2^n below 2^16 and y <= 255 * 2^n, so 256 * m + y < 2^24, and it is
   (h - v * 2^(k - n)) * 2^(24 - k + n): the bits left, zero below. *)
fn win_take{k:nat | k <= 24}{g,h,l:int | 0 <= l; l + g <= 16777216}{n:nat | n <= k; n <= 15}{p:int}(
    pfg: EXP2(24 - k, g), pfm: MUL(h, g, l), pfp: EXP2(n, p) | k: int(k),
    l: int(l),
    g: int(g),
    p: int(p)
):<> [v,g2,h2,l2:int | 0 <= v; v < p; 0 <= l2; l2 + g2 <= 16777216] (
    EXP2(24 - k + n, g2), MUL(h2, g2, l2) | @(int(v), int(g2), int(l2))
) = let
    prval () = exp2_ispos(pfp)
    prval () = exp2_ispos(pfg)
    prval () = exp2_is_mono(pfp, jpg_exp2_15())
    val [t:int] t = win_hi16(l)
    val [x:int] (pfx | x) = arith_mul_bounded{65535,32768}(t, p)
    prval () = mul_nat_nat_nat(pfx)
    val [v:int] v = win_div65536(x)
    val [y:int] (pfy | y) = arith_mul_bounded{255,32768}(l - 256 * t, p)
    prval () = mul_nat_nat_nat(pfy)
    prval (pfg2, pfgp) = exp2_mul(pfg, pfp)
    prval () = exp2_ispos(pfg2)
    (* l * 2^n = 256 * x + y = h * g2 *)
    prval pfl = mul_distribute2(mul_scale256(pfx), pfy)
    prval phg = mul_make{h,g * p}()
    prval () = mul_is_associative(pfm, pfgp, pfl, phg)
    (* 2^24 = g2 * 2^(k - n) *)
    prval [d:int] (_, pfd) = exp2_split{24 - k + n,k - n}(jpg_exp2_24(), pfg2)
    prval pfv = mul_assoc_const{v,d,g * p,16777216}(mul_commute(pfd))
    prval pfh2 = mul_distribute2(phg, mul_negate(pfv))
    (* m = (t - v * 2^(16 - n)) * 2^n, a multiple of 2^n below 2^16 *)
    prval [q:int] (_, pfq) = exp2_split{n,16 - n}(jpg_exp2_16(), pfp)
    prval pfvq = mul_assoc_const{v,q,p,65536}(mul_commute(pfq))
    prval () = mul_lt(mul_distribute2(pfx, mul_negate(pfvq)), mul_commute(pfq))
    prval () = mul_le_const{255}(pfy)
    prval () = mul_lt(pfh2, mul_commute(pfd))
    (* v < 2^n: l * 2^n <= (2^24 - 1) * 2^n *)
    prval () = mul_le_const{16777215}(pfl)
    prval () = exp2_is_mono(pfg2, jpg_exp2_24())
    prval () = exp2_ispos(pfg2)
in
    (pfg2, pfh2 | @(v, g * p, 256 * (x - 65536 * v) + y))
end

(* One byte b into a window of k <= 16 bits, right below them: with
   g = 256 * u the window becomes l + b * u, h becomes 256 * h + b, and
   l + (b + 1) * u <= l + g keeps it below 2^24. *)
fn win_put{k:nat | k <= 16}{g,h,l:int | 0 <= l; l + g <= 16777216}(
    pfg: EXP2(24 - k, g), pfm: MUL(h, g, l) | k: int(k),
    g: int(g),
    l: int(l),
    b: JpgByte
):<> JpgWin = let
    prval [u:int] (pfu, pmu) = exp2_split{8,16 - k}(pfg, jpg_exp2_8())
    prval () = mul_isfun(pmu, mul_make{256,u}())
    prval () = exp2_is_mono(pfu, jpg_exp2_16())
    prval () = exp2_ispos(pfu)
    val u = g / 256
    val [bu:int] (pfb | bu) = arith_mul_bounded{255,65536}(b, u)
    prval () = mul_le_const{255}(pfb)
    prval () = mul_nat_nat_nat(pfb)
    prval ph = mul_make{256 * h,u}()
    prval () = mul_is_associative(mul_make{h,256}(), pmu, ph, pfm)
in
    (pfu, mul_distribute2(ph, pfb) | @{k = k + 8, g = u, l = l + bu})
end

(* Whether the entropy-coded data still flows, or has ended at a marker or at the end of the input. *)
datatype JpgData =
    | JpgDataFlows of ()
    | JpgDataEnded of ()

fn jpg_data_ended(data: JpgData):<> bool =
    case+ data of
    | JpgDataFlows() => false
    | JpgDataEnded() => true

(* The bit reader over an input of n bytes: the stream position never passes the
   end of the input. It reads the stream as stb's 32-bit buffer does (refilled
   past 24 bits when fewer bits are held than a read needs): the bits past the
   window's 24 are one byte, held aside (pend bits, 0 or 8) until there is room
   for it, so the stream bytes read, and the marker found, are stb's. *)
typedef JpgBits(n:int) = @{
    win = JpgWin,
    pend = [p:int | p == 0 || p == 8] int(p),
    pend_byte = JpgByte,
    marker = JpgByte,
    data = JpgData,
    src_pos = [p:nat | p <= n] int(p)
}

fn bitstream_init{n,p:nat | p <= n}(p0: int(p)):<> JpgBits(n) =
    @{
        win = win_empty(),
        pend = 0,
        pend_byte = 0,
        marker = JPG_MARK_NONE,
        data = JpgDataFlows(),
        src_pos = p0
    }

typedef MarkerRead(lo:int,n:int) = @{
    pos = [p:nat | lo <= p; p <= n] int(p),
    mark = JpgByte
}

(* Scan forward over 0xFF fill bytes: the cursor strictly increases towards
   nsrc, so nsrc - pos is the measure. *)
fun skip_ff_bytes{c:nat}{n:jpg_len}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    pos: int(p)
):<> MarkerRead(p, n) =
    if pos >= nsrc then
        @{pos = pos, mark = JPG_MARK_NONE}
    else let
        val c = byte_or_zero(src, pos)
    in
        if c = 255 then
            skip_ff_bytes(src, nsrc, pos + 1)
        else
            @{pos = pos + 1, mark = c}
    end

(* The next byte of the entropy-coded data (0xFF 0x00 is a data 0xFF), or ~1
   when the data has ended: at a marker (kept in marker) or at the end of the
   input, and from then on. *)
fun stream_byte{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
):<!ntm,!wrt> [b:int | ~1 <= b; b < 256] int(b) = let
    val pos = bst.src_pos
in
    if jpg_data_ended(bst.data) then
        ~1
    else if pos >= nsrc then let
        val () = bst.data := JpgDataEnded()
    in
        ~1
    end else let
        val b0 = byte_or_zero(src, pos)
        val () = bst.src_pos := pos + 1
    in
        if b0 <> 255 then
            b0
        else let
            val res = skip_ff_bytes(src, nsrc, pos + 1)
            val () = bst.src_pos := res.pos
        in
            if res.mark <> 0 then let
                val () = bst.marker := res.mark
                and () = bst.data := JpgDataEnded()
            in
                ~1
            end else
                255
        end
    end
end

(* Fills the buffer past 24 bits: the byte held aside goes into the window
   first, then stream bytes go in (the last one aside when the window holds more
   than 16 bits). At most one move and four reads. *)
fun grow_buffer_loop{n:jpg_len}{c:nat}{r:nat} .<r>. (
    r: int(r),
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
):<!ntm,!wrt> void =
    if r <= 0 then
        ()
    else let
        val (pfg, pfm | w) = bst.win
        val pk = bst.pend
    in
        if w.k + pk > 24 then
            ()
        else if pk > 0 then let
            val () = bst.win := win_put(pfg, pfm | w.k, w.g, w.l, bst.pend_byte)
            val () = bst.pend := 0
        in
            grow_buffer_loop(r - 1, src, nsrc, bst)
        end else let
            val b = stream_byte(src, nsrc, bst)
        in
            if b < 0 then
                ()
            else if w.k <= 16 then let
                val () = bst.win := win_put(pfg, pfm | w.k, w.g, w.l, b)
            in
                grow_buffer_loop(r - 1, src, nsrc, bst)
            end else let
                val () = bst.pend_byte := b
                val () = bst.pend := 8
            in
                ()
            end
        end
    end

fun grow_buffer{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
):<!ntm,!wrt> void = grow_buffer_loop(5, src, nsrc, bst)

(* A read of nb bits when the window holds fewer: stb refills when the bits
   it holds (the window and the byte aside) are fewer than nb; otherwise the
   byte aside is what the window lacks. *)
fun bits_refill
    {n:jpg_len}
    {c:nat}
    {k:nat}
    {g,h,l:int | 0 <= l; l + g <= 16777216}
    {nb:int | k < nb; nb <= 16}
(
    pfg: EXP2(24 - k, g), pfm: MUL(h, g, l) | src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    k: int(k),
    g: int(g),
    l: int(l),
    nb: int(nb)
):<!ntm,!wrt> void =
    if k + bst.pend < nb then
        grow_buffer(src, nsrc, bst)
    else let
        val () = bst.win := win_put(pfg, pfm | k, g, l, bst.pend_byte)
    in
        bst.pend := 0
    end

(* At least nb bits in the window, unless the data ends first. *)
fun bits_need{n:jpg_len}{c:nat}{nb:int | 1 <= nb; nb <= 16}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    nb: int(nb)
):<!ntm,!wrt> void = let
    val (pfg, pfm | w) = bst.win
in
    if w.k < nb then
        bits_refill(pfg, pfm | src, nsrc, bst, w.k, w.g, w.l, nb)
    else
        ()
end

(* An empty buffer, for a new scan or after a restart marker. *)
fun bits_clear{n:nat}(bst: &JpgBits(n) >> _):<!ntm,!wrt> void = let
    val () = bst.win := win_empty()
in
    bst.pend := 0
end

(* At a restart stb refills when it holds fewer than 24 bits (a marker must
   follow). *)
fun bits_restart_fill{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
):<!ntm,!wrt> void =
    if win_bits(bst.win) + bst.pend < 24 then
        grow_buffer(src, nsrc, bst)
    else
        ()

(* The next nb bits as a signed value (the JPEG extend rule): the top bit set
   gives the bits v as they are, clear gives v - (2^nb - 1). 0 when the stream
   ends first. *)
fun extend_receive{n:jpg_len}{c:nat}{nb:int | 1 <= nb; nb <= 15}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    nb: int(nb)
):<!ntm,!wrt> [p,x:int | 1 - p <= x; x <= p - 1] (EXP2(nb, p) | int(x)) = let
    val () = bits_need(src, nsrc, bst, nb)
    val (pfg, pfm | w) = bst.win
in
    if w.k < nb then let
        prval pfp = exp2_istot{nb}()
        prval () = exp2_ispos(pfp)
    in
        (pfp | 0)
    end else let
        val (pfp | p) = jpg_pow2(nb)
        prval () = exp2_ispos(pfp)
        val half = p / 2
        val (pfg2, pfm2 | r) = win_take(pfg, pfm, pfp | w.k, w.l, w.g, p)
        val () = bst.win := win_make(pfg2, pfm2 | w.k - nb, r.1, r.2)
        val v = r.0
    in
        if v >= half then (pfp | v) else (pfp | v - p + 1)
    end
end

fun get_bits{n:jpg_len}{c:nat}{nb:int | 1 <= nb; nb <= 14}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    nb: int(nb)
):<!ntm,!wrt> [p,v:int | 0 <= v; v < p] (EXP2(nb, p) | int(v)) = let
    val () = bits_need(src, nsrc, bst, nb)
    val (pfg, pfm | w) = bst.win
in
    if w.k < nb then let
        prval pfp = exp2_istot{nb}()
        prval () = exp2_ispos(pfp)
    in
        (pfp | 0)
    end else let
        val (pfp | p) = jpg_pow2(nb)
        val (pfg2, pfm2 | r) = win_take(pfg, pfm, pfp | w.k, w.l, w.g, p)
        val () = bst.win := win_make(pfg2, pfm2 | w.k - nb, r.1, r.2)
    in
        (pfp | r.0)
    end
end

fun get_bit{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
):<!ntm,!wrt> [b:nat | b <= 1] int(b) = let
    val () = bits_need(src, nsrc, bst, 1)
    val (pfg, pfm | w) = bst.win
in
    if w.k < 1 then
        0
    else let
        val (pfg2, pfm2 | r) = win_take(pfg, pfm, EXP2ind(EXP2bas()) | w.k, w.l, w.g, 2)
        val () = bst.win := win_make(pfg2, pfm2 | w.k - 1, r.1, r.2)
    in
        r.0
    end
end

(* A decoded symbol, or ~1 for a code the table does not hold (or a stream
   that ended inside it). *)
typedef HuffRead = [s:int | ~1 <= s; s < 256] int(s)

(* Code lengths 10..16 (the fast table covers shorter ones); 17 means none. *)
fun huff_slow_step{t:nat | t < 8}{k:int | 10 <= k; k <= 17} .<17-k>. (
    hl: &HuffLims,
    slot: int(t),
    temp: Nat,
    k: int(k)
):<> [r:int | 10 <= r; r <= 17] int(r) =
    if k >= 17 then
        17
    else if temp < (hl.[18 * slot + k]).maxcode then
        k
    else
        huff_slow_step(hl, slot, temp, k + 1)

(* A code of j = 10..16 bits: its top 8 bits and the j - 8 after them give
   the code; the window moves past it only when the table holds it. *)
fun huff_decode_slow{n:nat}{t:nat | t < 8}{k:nat | k <= 24}{g,h,l:int | 0 <= l; l + g <= 16777216}(
    pfg: EXP2(24 - k, g), pfm: MUL(h, g, l) | hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    bst: &JpgBits(n) >> _,
    k: int(k),
    g: int(g),
    l: int(l)
):<!ntm,!wrt> HuffRead = let
    val j = huff_slow_step(hl, slot, l / 256, 10)
in
    if j = 17 then
        ~1
    else if j > k then
        ~1
    else let
        val (pfa, pma | ra) = win_take(pfg, pfm, jpg_exp2_8() | k, l, g, 256)
        val (pfp | p) = jpg_pow2(j - 8)
        prval () = exp2_is_mono(pfp, jpg_exp2_8())
        val (pfb, pmb | rb) = win_take(pfa, pma, pfp | k - 8, ra.2, ra.1, p)
        val (_ | hi) = arith_mul_bounded{255,256}(ra.0, p)
        val c = hi + rb.0 + (hl.[18 * slot + j]).delta
    in
        if c < 0 then
            ~1
        else if c >= 256 then
            ~1
        else let
            val () = bst.win := win_make(pfb, pmb | k - j, rb.1, rb.2)
        in
            (hs.[257 * slot + c]).sym
        end
    end
end

(* The 9 bits at the top of the window: the lookahead index. *)
fn huff_peek9(w: JpgWin):<> [i:nat | i < 512] int(i) = let
    val (pfg, _ | r) = w
    prval () = exp2_ispos(pfg)
in
    r.l / 32768
end

fun huff_decode{n:jpg_len}{c:nat}{t:nat | t < 8}(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    bst: &JpgBits(n) >> _
):<!ntm,!wrt> HuffRead = let
    val () = bits_need(src, nsrc, bst, 16)
    val (pfg, pfm | w) = bst.win
    prval () = exp2_ispos(pfg)
    val f = hf.[512 * slot + w.l / 32768]
in
    if f < JPG_FAST_NONE then let
        val s = f / 256
        val e = hs.[257 * slot + f % 256]
    in
        if s > w.k then
            ~1
        else let
            val (pfp | p) = jpg_pow2(s)
            val (pfg2, pfm2 | r) = win_take(pfg, pfm, pfp | w.k, w.l, w.g, p)
            val () = bst.win := win_make(pfg2, pfm2 | w.k - s, r.1, r.2)
        in
            e.sym
        end
    end else
        huff_decode_slow{n}(pfg, pfm | hs, hl, slot, bst, w.k, w.g, w.l)
end

(* ---- building a table from a DHT segment ---- *)
fun huff_size_put{t:nat | t < 8}{k:nat | k <= 256}(
    hs: &HuffSyms,
    slot: int(t),
    k: int(k),
    sz: HuffLen
):<!ntm,!wrt> void = let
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
):<!ntm,!wrt> void = let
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
):<!ntm,!wrt> void =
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
):<!ntm,!wrt> [r:int | r == ~1 || (0 <= r && r <= 256)] int(r) =
    if i >= 16 then let
        val () = huff_size_put(hs, slot, k, 0)
    in
        k
    end else let
        val cnt = byte_or_zero(src, soff + i)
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
fn len_unit{j:int | 1 <= j; j <= 16}(
    j: int(j)
):<> [u:int | 1 <= u; u <= 32768; j > 9 || u >= 128] int(u) =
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
fn len_first_code{j:int | 1 <= j; j <= 16}{s:nat}(j: int(j), s: int(s)):<> [q:nat | q <= s] int(q) =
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
):<!wrt> void =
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
):<!wrt> void =
    if i >= 512 then
        ()
    else let
        val () = hf.[512 * slot + i] := JPG_FAST_NONE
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
):<!wrt> [k2,s2:nat | k <= k2; k2 <= 256; s2 <= 32768 * k2] @(int(k2), int(s2)) =
    if k >= 256 then
        @(k, s)
    else if (hs.[257 * slot + k]).size = j then let
        val () =
            if j <= 9 then
                fill_fast_entries(hf, slot, 256 * j + k, s / 128, u / 128, 0)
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
(
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    j: int(j),
    k: int(k),
    s: int(s)
):<!ntm,!wrt> void =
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
):<!ntm,!wrt> [k:int | ~1 <= k; k <= 256] int(k) = let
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
fun fast_ac_shift9{x:nat | x < 512}{l:nat} .<l>. (
    x: int(x),
    l: int(l)
):<> [y:nat | y < 512] int(y) =
    if l <= 0 then
        x
    else
        fast_ac_shift9((2 * x) % 512, l - 1)

(* x shifted right by r bits. *)
fun fast_ac_halve{x:nat | x < 512}{r:nat} .<r>. (x: int(x), r: int(r)):<> [y:nat | y < 512] int(y) =
    if r <= 0 then x else fast_ac_halve(x / 2, r - 1)

(* 2^m for a value width of 1..9 bits. *)
fn fast_ac_pow2{m:int | 1 <= m; m <= 9}(m: int(m)):<> [w:int | 2 <= w; w <= 512] int(w) =
    case+ m of
    | 1 => 2
    | 2 => 4
    | 3 => 8
    | 4 => 16
    | 5 => 32
    | 6 => 64
    | 7 => 128
    | 8 => 256
    | _ => 512

(* The value of the magbits bits that follow a code of length len in the
   lookahead index i, extended to a signed coefficient (len + magbits <= 9):
   below half its range it is v - (2^magbits - 1). *)
fn fast_ac_value{i:nat | i < 512}{l,m:nat | 1 <= m; l + m <= 9}(
    i: int(i),
    len: int(l),
    magbits: int(m)
):<> [v:int | ~511 <= v; v < 512] int(v) = let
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
):<!ntm,!wrt> void = let
    val slot = 4 + a
    val fast = hf.[512 * slot + i]
    val () = fac.[512 * a + i] := @{s = 0, run = 0, cf = 0}
in
    if fast < JPG_FAST_NONE then let
        val e = hs.[257 * slot + fast % 256]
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
):<!ntm,!wrt> void =
    if i >= 512 then
        ()
    else let
        val () = fast_ac_one(fac, hf, hs, a, i)
    in
        build_fast_ac_loop(fac, hf, hs, a, i + 1)
    end

fun build_fast_ac(fac: &FastAcTab, hf: &HuffFast, hs: &HuffSyms, a: JpgSel):<!ntm,!wrt> void =
    build_fast_ac_loop(fac, hf, hs, a, 0)

#endif
