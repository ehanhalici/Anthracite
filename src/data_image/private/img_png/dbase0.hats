(* ---- Huffman codes ----
   A code of at most 15 bits is held in canonical form: for each length l,
   the symbols of that length in value order, in row l of the symbol array (row l starts at l * ns),
   and their number. The rank of a decoded code among the codes of its length, below that number, is
   a proven position in the row. *)
typedef Len15 = [l:nat | l <= 15] int(l)
typedef SymOf(ns:int) = [s:nat | s < ns] int(s)
typedef CountOf(ns:int) = [c:nat | c <= ns] int(c)
(* The two arrays of a code over ns symbols: the number of symbols of each length, and the 16 rows
   of symbols (row l is the symbols of length l, from l * ns). They are separate stack arrays (a
   record with array fields has no C layout in this compiler). *)
typedef CountsOf(ns:int) = @[CountOf(ns)][16]
typedef SymsOf(ns:int) = @[SymOf(ns)][16 * ns]

(* Row l of 16 rows of ns: the next row still fits. *)
prfn row_fits{l,ns,c:nat | l <= 15}(pf: MUL(l, ns, c)): [c + ns <= 16 * ns] void = let
    prval pr = mul_make{15 - l,ns}()
    prval () = mul_nat_nat_nat(pr)
    prval pt = mul_distribute2(pf, pr)
    prval () = mul_elim(pt)
in
end

fun huff_init{ns:nat | 1 <= ns; ns <= 288}(
    counts: &CountsOf(ns)? >> CountsOf(ns),
    syms: &SymsOf(ns)? >> SymsOf(ns),
    ns: int(ns)
):<!ntm,!wrt> void = let
    val () = array_initize_elt<CountOf(ns)>(counts, i2sz(16), 0)
in
    array_initize_elt<SymOf(ns)>(syms, g1int2uint_int_size(16 * ns), 0)
end

(* The symbols of length len among the first nsym lengths (from offset o), in value order, placed in
   the row at base from position i on; the position after them. *)
fun scan_len
    {nl,ns:nat | nl <= SZ_MAX; ns <= 288}
    {o,nsym:nat | o + nsym <= nl; nsym <= ns}
    {l,base:nat | l <= 15}
    {s,i:nat | s <= nsym; i <= s}
    .<nsym-s>.
(
    pfm: MUL(l, ns, base) | lens: &(@[Len15][nl]),
    syms: &SymsOf(ns),
    base: int(base),
    o: int(o),
    nsym: int(nsym),
    len: int(l),
    s: int(s),
    i: int(i)
):<!wrt> [q:nat | i <= q; q <= nsym] int(q) =
    if s >= nsym then
        i
    else if lens.[o + s] = len then let
        prval () = row_fits(pfm)
        val () = syms.[base + i] := s
    in
        scan_len(pfm | lens, syms, base, o, nsym, len, s + 1, i + 1)
    end else
        scan_len(pfm | lens, syms, base, o, nsym, len, s + 1, i)

(* The rows of lengths l .. 15, each row filled from its base: the row's symbols and their number.
   *)
fun build_rows
    {nl,ns:nat | nl <= SZ_MAX; ns <= 288}
    {o,nsym:nat | o + nsym <= nl; nsym <= ns}
    {l,base:nat | 1 <= l; l <= 16; base <= 4608}
    .<16-l>.
(
    pfm: MUL(l, ns, base) | lens: &(@[Len15][nl]),
    counts: &CountsOf(ns),
    syms: &SymsOf(ns),
    ns: int(ns),
    base: int(base),
    o: int(o),
    nsym: int(nsym),
    l: int(l)
):<!wrt> void =
    if l >= 16 then
        ()
    else let
        val q = scan_len(pfm | lens, syms, base, o, nsym, l, 0, 0)
        val () = counts.[l] := q
        prval pfn = mul_add_const{1}(pfm)
        prval () = arith_mul_nat_bound{16,288}(pfn)
    in
        build_rows(pfn | lens, counts, syms, ns, base + ns, o, nsym, l + 1)
    end

(* The code of the nsym lengths from offset o of lens. Length 0 is no code; a length list that is
   not a prefix code is built as it stands, and decodes the way it counts. *)
fun huff_build
    {nl,ns:nat | nl <= SZ_MAX; 1 <= ns; ns <= 288}
    {o,nsym:nat | o + nsym <= nl; nsym <= ns}
(
    lens: &(@[Len15][nl]),
    counts: &CountsOf(ns),
    syms: &SymsOf(ns),
    ns: int(ns),
    o: int(o),
    nsym: int(nsym)
):<!ntm,!wrt> void = let
    prval pfm = mul_make{1,ns}()
    prval () = arith_mul_nat_bound{16,288}(pfm)
in
    build_rows(pfm | lens, counts, syms, ns, ns, o, nsym, 1)
end

(* One symbol, or ~1 when the code is exhausted (a length of 16 bits) or the stream failed. The rank
   r < 2^(len-1) of the bits read so far among the codes of this length grows by one bit per level.
   *)
fun hdec_loop
    {c:nat}
    {ns:nat | 1 <= ns; ns <= 288}
    {l:int | 1 <= l; l <= 16}
    {p:int}
    {r:nat | r < p}
    {base:nat | base <= 4608}
    .<16-l>.
(
    pf: EXP2(l - 1, p), pfm: MUL(l, ns, base) | src: !BufN(c),
    st: &BitSOf(c),
    counts: &CountsOf(ns),
    syms: &SymsOf(ns),
    ns: int(ns),
    base: int(base),
    len: int(l),
    r: int(r)
):<1> [s:int | ~1 <= s; s < ns] int(s) =
    if len >= 16 then
        ~1
    else if is_on(st.err) then
        ~1
    else let
        prval () = exp2_is_mono(pf, exp2_const_14())
        val b = read_one_bit(src, st)
        val d = 2 * r + b
        val cnt = counts.[len]
    in
        if d < cnt then let
            prval () = row_fits(pfm)
        in
            syms.[base + d]
        end else let
            prval pfn = mul_add_const{1}(pfm)
            prval () = arith_mul_nat_bound{16,288}(pfn)
        in
            hdec_loop(EXP2ind(pf), pfn | src, st, counts, syms, ns, base + ns, len + 1, d - cnt)
        end
    end

fun huff_decode{c:nat}{ns:nat | 1 <= ns; ns <= 288}(
    src: !BufN(c),
    st: &BitSOf(c),
    counts: &CountsOf(ns),
    syms: &SymsOf(ns),
    ns: int(ns)
):<1> [s:int | ~1 <= s; s < ns] int(s) = let
    prval pfm = mul_make{1,ns}()
    prval () = arith_mul_nat_bound{16,288}(pfm)
in
    hdec_loop(EXP2bas(), pfm | src, st, counts, syms, ns, ns, 1, 0)
end

(* ---- match lengths and distances ---- *)

(* The length of a match symbol 257..287: the base of its bit count, the symbol's place in the
   group, and the extra bits. *)
fun length_of{c:nat}{s:nat | 257 <= s; s <= 287}(
    src: !BufN(c),
    st: &BitSOf(c),
    s: int(s)
):<!ntm,!wrt> [n:nat | n <= 514] int(n) =
    if s < 265 then
        s - 254
    else if s = 285 then
        258
    else let
        val e = (s - 261) / 4
        val g = (s - 261) % 4
        val (pfe | @(pw, extra)) = read_bits(src, st, e)
        prval () = exp2_is_mono(pfe, exp2_const_6())
        val (pfm | gp) = arith_mul_bounded{3,64}(g, pw)
        prval () = mul_nat_nat_nat(pfm)
    in
        4 * pw + 3 + gp + extra
    end

(* The weight of the symbol's place in its group of two: all of pw, or none. *)
fn group_share{g:nat | g <= 1}{p:nat}(g: int(g), pw: int(p)):<> [m:nat | m <= p] int(m) =
    if g = 1 then pw else 0

(* The distance of a distance symbol 0..31 (~1 when the code failed, which is distance 0). *)
fun dist_of{c:nat}{s:int | ~1 <= s; s <= 31}(
    src: !BufN(c),
    st: &BitSOf(c),
    s: int(s)
):<!ntm,!wrt> [n:nat | n <= 65536] int(n) =
    if s < 4 then
        s + 1
    else let
        val e = (s - 2) / 2
        val g = (s - 2) % 2
        val (pfe | @(pw, extra)) = read_bits(src, st, e)
        val gp = group_share(g, pw)
    in
        2 * pw + 1 + gp + extra
    end

(* A back-reference copies ln bytes from d behind the end of the window, byte by byte (the span may
   overlap itself). The window is grown once and viewed once; reads (index < b + i) and writes
   (index < b + ln) are then proven. *)
fun copy_loop
    {nd:nat | nd <= SZ_MAX}
    {b,ln:nat | b + ln <= nd}
    {d:nat | d <= b}
    {i:nat | i <= ln}
    .<ln-i>.
(dst: !BufN(nd), b: int(b), d: int(d), ln: int(ln), i: int(i)):<!wrt> void =
    if i >= ln then
        ()
    else let
        val by = bufn_get(dst, b - d + i)
        val () = bufn_set(dst, b + i, by)
    in
        copy_loop(dst, b, d, ln, i + 1)
    end

(* False when the distance is not within the window: the caller rejects the stream. *)
fun copy_out{d:int}{ln:nat | ln <= 514}(dst: &Buf, dist: int(d), ln: int(ln)):<1> bool = let
    val () = buf_index_var(dst)
    val b = bufn_len(dst)
in
    if dist <= 0 then let
        val () = buf_unindex_var(dst)
    in
        false
    end else if dist > b then let
        val () = buf_unindex_var(dst)
    in
        false
    end else let
        val () = bufn_reserve(dst, b + ln)
        val () = copy_loop(dst, b, dist, ln, 0)
        val () = bufn_set_len(dst, b + ln)
        val () = buf_unindex_var(dst)
    in
        true
    end
end
