(* The two indexed tables of the document owner.

   GapOf(t, lo): the text gap buffer. t is the text length, lo the physical
   position of the gap. The physical bytes in use are [0, t + hi - lo) and the
   constructor states that they lie inside the capacity m (lo <= hi, lo <= t),
   so the byte at p < t is physical p before the gap and p + hi - lo after it,
   both below m: doc_byte_at has no check.

   NodesOf(n): the node table. n nodes of 64 bytes (16 words) lie inside the
   capacity c, so word 16*i + f of node i < n has no check either.

   Both capacities are sizes (m, c <= SZ_MAX: every BufN below comes from bufn_reserve or
   bufn_capacity, whose results carry that bound), so the text length t <= m and the node
   count n <= c / 64 are bounded by the storage itself: gap_bounds / nodes_bounds open the
   constructors and give doc_bounds (doc.sats) with no runtime step.

   Both are rebuilt only through constructors, so the facts are theorems of the
   code below, not claims. *)
datavtype GapOf(int,int) =
    | {t,lo,hi,m:nat | lo <= hi; lo <= t; t + hi - lo <= m; m <= SZ_MAX} GAP(t, lo) of (
          BufN(m),
          int(lo),
          int(hi),
          int(t)
      )

vtypedef GapAt(t:int) = [lo:nat] GapOf(t, lo)
vtypedef Gap = [t:nat] GapAt(t)

(* The text a gap holds fits its capacity, a size. *)
prfn gap_bounds{t,lo:nat}(g: !GapOf(t, lo)): [t <= DOC_TEXT_MAX] void =
    case+ g of
    | GAP(_, _, _, _) => ()

datavtype NodesOf(int) =
    | {n,c:nat | 64 * n <= c; c <= SZ_MAX} NODES(n) of (BufN(c), int(n))

(* 64 bytes per node inside a capacity that is a size. *)
prfn nodes_bounds{n:nat}(g: !NodesOf(n)): [n <= DOC_NODE_MAX] void =
    case+ g of
    | NODES(_, _) => ()

(* An owned Buf is reopened with its capacity bounded below by k (the capacity
   itself is not preserved by the C-side copies, only this lower bound is
   needed). *)
fun bn_reopen{k:nat}(b: Buf, k: int(k)): [m:nat | k <= m; m <= SZ_MAX] BufN(m) = let
    val bi = buf_index_open(b)
    var bn = bi
    val () = bufn_reserve(bn, k)
in
    bn
end

fun bn_back{k:nat}(b: &Buf >> BufN(m), k: int(k)): #[m:nat | k <= m; m <= SZ_MAX] void = let
    val () = buf_index_var(b)
in
    bufn_reserve(b, k)
end

fun max_ge{a,b:nat}(x: int(a), y: int(b)): [r:nat | r >= a; r >= b] int(r) = if x > y then x else y

fun clamp_le{t,a:nat}(top: int(t), a: int(a)): [r:nat | r <= t; r <= a; r == a || r == t] int(r) =
    if a > top then top else a

(* The steps a walk over the range [lo, hi) can take: hi - lo. An empty or inverted
   range has no step to take (an empty walk, not an error); every walk below that
   uses it as fuel stops on its own bounds first, so this is only its termination
   budget. *)
fun walk_left(lo: int, hi: int): [k:nat] int(k) = let
    val k = airlock_int(isub(hi, lo))
in
    if k > 0 then k else 0
end

(* A stored word read back as a natural number / as a node index or ~1 (none). The
   code that writes these words never stores anything below the range; if one ever
   does, it is reported and read as 0 / as none, never passed on as a valid value. *)
fun stored_nat(what: string, v: int): [n:nat] int(n) = let
    val k = airlock_int(v)
in
    if k >= 0 then
        k
    else let
        val () = println!(
            "event=stored_value status=rejected reason=negative field=",
            what,
            " value=",
            v
        )
    in
        0
    end
end

fun stored_ref(what: string, v: int): [r:int | r >= ~1] int(r) = let
    val k = airlock_int(v)
in
    if k >= ~1 then
        k
    else let
        val () = println!(
            "event=stored_value status=rejected reason=below_none field=",
            what,
            " value=",
            v
        )
    in
        ~1
    end
end

(* ---- the gap ---- *)
fun gap_make{w:nat}(want: int(w)): GapOf(0, 0) = let
    val b = bufn_make(want + 1)
    val w = bufn_capacity(b)
    val () = bufn_set_len(b, w)
in
    GAP(b, 0, w, 0)
end

fun gap_free{t:nat}(g: GapAt(t)): void = let
    val+ ~GAP(b, _, _, _) = g
in
    bufn_free(b)
end

fun gap_len{t,lo:nat}(g: !GapOf(t, lo)): int(t) =
    case+ g of
    | @GAP(_, _, _, len) => let
            val v = len
        in
            fold@(g);
            v
        end

fun gap_lo{t,lo:nat}(g: !GapOf(t, lo)): int(lo) =
    case+ g of
    | @GAP(_, lo, _, _) => let
            val v = lo
        in
            fold@(g);
            v
        end

fun gap_hi{t,lo:nat}(g: !GapOf(t, lo)): int =
    case+ g of
    | @GAP(_, _, hi, _) => let
            val v = hi
        in
            fold@(g);
            v
        end

fun gap_ptr{t,lo:nat}(g: !GapOf(t, lo)): ptr =
    case+ g of
    | @GAP(b, _, _, _) => let
            val p = bufn_ptr(b)
        in
            fold@(g);
            p
        end

fun gap_byte{t,lo,p:nat | p < t}(g: !GapOf(t, lo), p: int(p)): [v:nat | v < 256] int(v) =
    case+ g of
    | @GAP(b, lo, hi, _) =>
        if p < lo then let
            val v = bufn_get(b, p)
        in
            fold@(g);
            v
        end else let
            val v = bufn_get(b, p + (hi - lo))
        in
            fold@(g);
            v
        end

(* Slide the gap to logical position at <= t: bytes cross the gap, t is kept. *)
fun gap_slide_back{t,m,lo,hi,a:nat | a < lo; lo <= hi; lo <= t; t + hi - lo <= m; a <= t}(
    b: BufN(m),
    lo: int(lo),
    hi: int(hi),
    len: int(t),
    at: int(a)
): GapOf(t, a) = let
    val bb = buf_index_close(b)
    val () = buf_move_within(bb, hi - (lo - at), at, lo - at)
    val b2 = bn_reopen(bb, len + (hi - (lo - at)) - at)
in
    GAP(b2, at, hi - (lo - at), len)
end

fun gap_slide_fwd{t,m,lo,hi,a:nat | lo < a; lo <= hi; lo <= t; t + hi - lo <= m; a <= t}(
    b: BufN(m),
    lo: int(lo),
    hi: int(hi),
    len: int(t),
    at: int(a)
): GapOf(t, a) = let
    val bb = buf_index_close(b)
    val () = buf_move_within(bb, lo, hi, at - lo)
    val b2 = bn_reopen(bb, len + (hi + (at - lo)) - at)
in
    GAP(b2, at, hi + (at - lo), len)
end

fun gap_move_to{t,a:nat | a <= t}(g: &GapAt(t) >> GapOf(t, a), at: int(a)): void = let
    val g0 = g
    val+ ~GAP(b, lo, hi, len) = g0
in
    if at < lo then
        g := gap_slide_back(b, lo, hi, len, at)
    else if at > lo then
        g := gap_slide_fwd(b, lo, hi, len, at)
    else
        g := GAP(b, lo, hi, len)
end

(* The gap, widened so that at least n + 64 bytes are free, with src (n bytes)
   put at lo. *)
fun gap_put_grow{t,m,lo,hi,n:nat | lo <= hi; lo <= t; t + hi - lo <= m}(
    b: BufN(m),
    lo: int(lo),
    hi: int(hi),
    len: int(t),
    src: !Buf,
    n: int(n)
): GapAt(t + n) = let
    val cap = bufn_capacity(b)
    val w = max_ge(cap + cap, len + n + 64)
    val nb = bufn_make(w)
    val () = bufn_set_len(nb, w)
    val bo = buf_index_close(b)
    val bn = buf_index_close(nb)
    val tail = len - lo
    val () = buf_copy_range(bn, 0, bo, 0, lo)
    val () = buf_copy_range(bn, lo, src, 0, n)
    val () = buf_copy_range(bn, w - tail, bo, hi, tail)
    val () = buf_free(bo)
    val nb2 = bn_reopen(bn, w)
in
    GAP(nb2, lo + n, w - tail, len + n)
end

fun gap_put_fit{t,m,lo,hi,n:nat | lo <= hi; lo <= t; t + hi - lo <= m; n <= hi - lo}(
    b: BufN(m),
    lo: int(lo),
    hi: int(hi),
    len: int(t),
    src: !Buf,
    n: int(n)
): GapAt(t + n) = let
    val bb = buf_index_close(b)
    val () = buf_copy_range(bb, lo, src, 0, n)
    val b2 = bn_reopen(bb, len + hi - lo)
in
    GAP(b2, lo + n, hi, len + n)
end

(* Insert the n bytes of src at the gap (the caller moved the gap to the
   insertion point). *)
fun gap_insert{t,n:nat}(g: &GapAt(t) >> GapAt(t + n), src: !Buf, n: int(n)): void = let
    val g0 = g
    val+ ~GAP(b, lo, hi, len) = g0
in
    if hi - lo >= n then
        g := gap_put_fit(b, lo, hi, len, src, n)
    else
        g := gap_put_grow(b, lo, hi, len, src, n)
end

(* Drop the logical bytes [a, e): the gap is moved to a, then widened over them. *)
fun gap_remove{t,a,e:nat | a <= e; e <= t}(
    g: &GapAt(t) >> GapAt(t - (e - a)),
    a: int(a),
    e: int(e)
): void = let
    val () = gap_move_to(g, a)
    val g0 = g
    val+ ~GAP(b, lo, hi, tl) = g0
in
    g := GAP(b, lo, hi + (e - lo), tl - (e - lo))
end

fun gap_copy_out{t,lo:nat}(g: !GapOf(t, lo), dst: !Buf, dst_off: int, src_off: int, n: int): void =
    case+ g of
    | @GAP(b, lo, hi, len) => let
            val () = buf_unindex_var(b)
            val () = buf_copy_range(dst, dst_off, b, src_off, n)
            val () = bn_back(b, len + hi - lo)
        in
            fold@(g)
        end

fun gap_copy_ptr{t,lo:nat}(
    g: !GapOf(t, lo),
    src_off: int,
    dst: ptr,
    dst_cap: int,
    dst_off: int,
    n: int
): void =
    case+ g of
    | @GAP(b, lo, hi, len) => let
            val () = buf_unindex_var(b)
            val () = buf_copy_to_ptr(b, src_off, dst, dst_cap, dst_off, n)
            val () = bn_back(b, len + hi - lo)
        in
            fold@(g)
        end

(* ---- the node table ---- *)
fun nodes_make(): NodesOf(0) = let
    val b = bufn_make(64 * 64)
in
    NODES(b, 0)
end

fun nodes_free{n:nat}(g: NodesOf(n)): void = let
    val+ ~NODES(b, _) = g
in
    bufn_free(b)
end

fun nodes_count{n:nat}(g: !NodesOf(n)): int(n) =
    case+ g of
    | @NODES(_, n) => let
            val v = n
        in
            fold@(g);
            v
        end

(* One more node at index n (its words are not yet written). *)
fun nodes_push{n:nat}(g: &NodesOf(n) >> NodesOf(n + 1)): void = let
    val g0 = g
    val+ ~NODES(b0, cnt) = g0
    var b = b0
    val () = bufn_reserve(b, 64 * (cnt + 1))
    val () = bufn_set_len(b, 64 * (cnt + 1))
in
    g := NODES(b, cnt + 1)
end

fun nodes_clear{n:nat}(g: &NodesOf(n) >> NodesOf(0)): void = let
    val g0 = g
    val+ ~NODES(b, _) = g0
    val () = bufn_set_len(b, 0)
in
    g := NODES(b, 0)
end

fun nodes_word{n,i,f:nat | i < n; f < 16}(g: !NodesOf(n), i: int(i), f: int(f)): int =
    case+ g of
    | @NODES(b, _) => let
            val v = bufn_get32(b, 16 * i + f)
        in
            fold@(g);
            v
        end

fun nodes_put{n,i,f:nat | i < n; f < 16}(g: !NodesOf(n), i: int(i), f: int(f), v: int): void =
    case+ g of
    | @NODES(b, _) => let
            val () = bufn_set32(b, 16 * i + f, v)
        in
            fold@(g)
        end

fun nodes_flat_get{n,k:nat | 4 * k + 4 <= 64 * n}(g: !NodesOf(n), k: int(k)): int =
    case+ g of
    | @NODES(b, _) => let
            val v = bufn_get32(b, k)
        in
            fold@(g);
            v
        end

fun nodes_flat_put{n,k:nat | 4 * k + 4 <= 64 * n}(g: !NodesOf(n), k: int(k), v: int): void =
    case+ g of
    | @NODES(b, _) => let
            val () = bufn_set32(b, k, v)
        in
            fold@(g)
        end
