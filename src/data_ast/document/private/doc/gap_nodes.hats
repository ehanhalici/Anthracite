(* Store word i of an owned table: the table is grown to hold it first (the
   capacity is then a static index), so the store is proven. A negative index
   stores nothing and is reported. *)
fun word_store(b: &Buf >> _, i: int, v: int):<1> void = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(b)
        val () = bufn_reserve(b, 4 * k + 4)
        val () = bufn_set32(b, k, v)
    in
        buf_unindex_var(b)
    end else
        println!("event=word_store status=rejected reason=negative_index index=", i)
end

(* Everything below, and every later group of doc.dats, uses the proven + - * / % and ~
   (foundation/arith_strict.hats). word_store above stays outside: its index is an unbounded line
   number, and the room 4 * i + 4 is left to the checked int product. *)
#include "foundation/arith_strict.hats"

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
fun bn_reopen{k:nat}(b: Buf, k: int(k)):<1> [m:nat | k <= m; m <= SZ_MAX] BufN(m) = let
    val bi = buf_index_open(b)
    var bn = bi
    val () = bufn_reserve(bn, k)
in
    bn
end

fun bn_back{k:nat}(b: &Buf >> BufN(m), k: int(k)):<1> #[m:nat | k <= m; m <= SZ_MAX] void = let
    val () = buf_index_var(b)
in
    bufn_reserve(b, k)
end

fn max_ge{a,b:nat}(x: int(a), y: int(b)):<> [r:nat | r >= a; r >= b] int(r) = if x > y then x else y

fn clamp_le{t,a:nat}(top: int(t), a: int(a)):<> [r:nat | r <= t; r <= a; r == a || r == t] int(r) =
    if a > top then top else a

(* A stored word read back as a natural number / as a node index or ~1 (none). The
   code that writes these words never stores anything below the range; if one ever
   does, it is reported and read as 0 / as none, never passed on as a valid value. *)
fun stored_rejected(reason: string, what: string, v: int):<1> void =
    println!("event=stored_value status=rejected reason=", reason, " field=", what, " value=", v)

fun stored_nat(what: string, v: int):<1> [n:nat] int(n) = let
    val k = airlock_int(v)
in
    if k >= 0 then
        k
    else let
        val () = stored_rejected("negative", what, v)
    in
        0
    end
end

(* A stored word read back as a size: a word outside 0 .. SZ_MAX is reported and read as 0. *)
fun stored_size(what: string, v: I32):<1> Sz =
    if v < 0 then let
        val () = stored_rejected("negative", what, v)
    in
        0
    end else if v > SZ_MAX_VALUE then let
        val () = stored_rejected("beyond_size", what, v)
    in
        0
    end else
        v

implement doc_stored_size(what, v) = stored_size(what, v)

(* clamp: a node's start and end are written only from a DocPos (node_init through doc_node_add,
   doc_node_close_at; doc_set_at excludes both fields, node_zero_at writes 0), so the stored word
   is always a position and neither branch changes it: they state its range for the type. *)
fn stored_pos(v: I32):<> DocPos =
    if v < 0 then
        0
    else if v > SZ_MAX_VALUE then
        SZ_MAX_VALUE
    else
        v

fun stored_ref(what: string, v: int):<1> [r:int | r >= ~1] int(r) = let
    val k = airlock_int(v)
in
    if k >= ~1 then
        k
    else let
        val () = stored_rejected("below_none", what, v)
    in
        ~1
    end
end

(* ---- the gap ---- *)
fun gap_make{w:nat | w <= SZ_MAX + 64}(want: int(w)):<1> GapOf(0, 0) = let
    val b = bufn_make(want + 1)
    val w = bufn_capacity(b)
    val () = bufn_set_len(b, w)
in
    GAP(b, 0, w, 0)
end

fun gap_free{t:nat}(g: GapAt(t)):<1> void = let
    val+ ~GAP(b, _, _, _) = g
in
    bufn_free(b)
end

fn gap_len{t,lo:nat}(g: !GapOf(t, lo)):<> int(t) =
    case+ g of
    | @GAP(_, _, _, len) => let
            val v = len
        in
            fold@(g);
            v
        end

fn gap_lo{t,lo:nat}(g: !GapOf(t, lo)):<> int(lo) =
    case+ g of
    | @GAP(_, lo, _, _) => let
            val v = lo
        in
            fold@(g);
            v
        end

fn gap_hi{t,lo:nat}(g: !GapOf(t, lo)):<> int =
    case+ g of
    | @GAP(_, _, hi, _) => let
            val v = hi
        in
            fold@(g);
            v
        end

fn gap_ptr{t,lo:nat}(g: !GapOf(t, lo)):<> ptr =
    case+ g of
    | @GAP(b, _, _, _) => let
            val p = bufn_ptr(b)
        in
            fold@(g);
            p
        end

fn gap_byte{t,lo,p:nat | p < t}(g: !GapOf(t, lo), p: int(p)):<> [v:nat | v < 256] int(v) =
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
fun gap_slide_back
    {t,m,lo,hi,a:nat | a < lo; lo <= hi; lo <= t; t + hi - lo <= m; a <= t; m <= SZ_MAX}
(b: BufN(m), lo: int(lo), hi: int(hi), len: int(t), at: int(a)):<1> GapOf(t, a) = let
    val k = arith_sub(lo, at)
    val hi2 = arith_sub(hi, k)
    val () = bufn_move(b, hi2, at, k)
in
    GAP(b, at, hi2, len)
end

fun gap_slide_fwd
    {t,m,lo,hi,a:nat | lo < a; lo <= hi; lo <= t; t + hi - lo <= m; a <= t; m <= SZ_MAX}
(b: BufN(m), lo: int(lo), hi: int(hi), len: int(t), at: int(a)):<1> GapOf(t, a) = let
    val k = arith_sub(at, lo)
    val () = bufn_move(b, lo, hi, k)
in
    GAP(b, at, arith_add(hi, k), len)
end

fun gap_move_to{t,a:nat | a <= t}(g: &GapAt(t) >> GapOf(t, a), at: int(a)):<1> void = let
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

(* The n bytes of src put at lo of the gap's buffer: the range lies inside the buffer (lo + n <= m,
   by the caller's proof) and inside the capacity of src; a range outside the capacity of src
   copies nothing and is reported. *)
fun gap_copy_from{m,k,lo,n:nat | lo + n <= m}(
    b: !BufN(m),
    lo: int(lo),
    src: !BufN(k),
    n: int(n)
):<1> void = let
    val room = bufn_capacity(src)
in
    if n <= room then
        bufn_copy(b, lo, src, 0, n)
    else
        stored_rejected("past_capacity", "gap_source", n)
end

fun gap_copy_in{m,lo,n:nat | lo + n <= m}(
    b: !BufN(m),
    lo: int(lo),
    src: !Buf,
    n: int(n)
):<1> void = let
    val () = buf_index_borrow(src)
    val () = gap_copy_from(b, lo, src, n)
in
    buf_unindex_borrow(src)
end

(* The bytes a grown gap asks for: the text after the insertion plus 64 spare. clamp: a sum within
   64 of I32_MAX is far past SZ_MAX, so bufn_make stops the process for it with or without the
   spare (the int addition used to stop it there); it is asked for as it is. *)
fn grow_want{s:nat}(s: int(s)):<> [w:pos | w >= s] int(w) = if s <= 2147483583 then s + 64 else s

(* The gap, widened so that at least n + 64 bytes are free, with src (n bytes)
   put at lo. *)
fun gap_put_grow{t,m,lo,hi,n:nat | lo <= hi; lo <= t; t + hi - lo <= m; m <= SZ_MAX; n <= SZ_MAX}(
    b: BufN(m),
    lo: int(lo),
    hi: int(hi),
    len: int(t),
    src: !Buf,
    n: int(n)
):<1> GapAt(t + n) = let
    val cap = bufn_capacity(b)
    val w = max_ge(cap + cap, grow_want(len + n))
    val nb = bufn_make(w)
    val cap_nb = bufn_capacity(nb)
    val () = bufn_set_len(nb, w)
    val tail = arith_sub(len, lo)
    val () = bufn_copy(nb, 0, b, 0, lo)
    val () = bufn_copy(nb, arith_sub(w, tail), b, hi, tail)
    val () = bufn_free(b)
    val () = gap_copy_in(nb, lo, src, n)
in
    GAP(nb, lo + n, w - tail, len + n)
end

fun gap_put_fit{t,m,lo,hi,n:nat | lo <= hi; lo <= t; t + hi - lo <= m; m <= SZ_MAX; n <= hi - lo}(
    b: BufN(m),
    lo: int(lo),
    hi: int(hi),
    len: int(t),
    src: !Buf,
    n: int(n)
):<1> GapAt(t + n) = let
    val cap_b = bufn_capacity(b)
    val () = gap_copy_in(b, lo, src, n)
in
    GAP(b, lo + n, hi, len + n)
end

(* Insert the n bytes of src at the gap (the caller moved the gap to the
   insertion point). *)
fun gap_insert{t:nat}{n:nat | n <= SZ_MAX}(
    g: &GapAt(t) >> GapAt(t + n),
    src: !Buf,
    n: int(n)
):<1> void = let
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
):<1> void = let
    val () = gap_move_to(g, a)
    val g0 = g
    val+ ~GAP(b, lo, hi, tl) = g0
in
    g := GAP(b, lo, hi + (e - lo), tl - (e - lo))
end

(* The t bytes of the text in order at dst[0, t): the bytes before the gap, [0, lo), then those
   after it, [hi, hi + t - lo); both lie inside the gap's capacity and dst holds t bytes. *)
fun gap_text_out{t,lo:nat}{m:nat | t <= m}(g: !GapOf(t, lo), dst: !BufN(m)):<1> void =
    case+ g of
    | @GAP(b, lo, hi, len) => let
            val () = bufn_copy(dst, 0, b, 0, lo)
            val () = bufn_copy(dst, lo, b, hi, arith_sub(len, lo))
        in
            fold@(g)
        end

(* The bytes [a, e) of the text in order at dst[0, e - a): those before the gap at their place,
   those after it moved by the gap's width; both lie inside the gap's capacity. *)
fun gap_range_out{t,lo:nat}{a,e:nat | a <= e; e <= t}{m:nat | e - a <= m}(
    g: !GapOf(t, lo),
    a: int(a),
    e: int(e),
    dst: !BufN(m)
):<1> void =
    case+ g of
    | @GAP(b, lo, hi, len) => let
            val () =
                if e <= lo then
                    bufn_copy(dst, 0, b, a, arith_sub(e, a))
                else if a >= lo then
                    bufn_copy(dst, 0, b, arith_add(hi, arith_sub(a, lo)), arith_sub(e, a))
                else let
                    val () = bufn_copy(dst, 0, b, a, arith_sub(lo, a))
                in
                    bufn_copy(dst, arith_sub(lo, a), b, hi, arith_sub(e, lo))
                end
        in
            fold@(g)
        end

(* ---- the node table ---- *)
fun nodes_make():<1> NodesOf(0) = let
    val b = bufn_make(64 * 64)
in
    NODES(b, 0)
end

fun nodes_free{n:nat}(g: NodesOf(n)):<1> void = let
    val+ ~NODES(b, _) = g
in
    bufn_free(b)
end

fn nodes_count{n:nat}(g: !NodesOf(n)):<> int(n) =
    case+ g of
    | @NODES(_, n) => let
            val v = n
        in
            fold@(g);
            v
        end

(* One more node at index n (its words are not yet written). *)
fun nodes_push{n:nat}(g: &NodesOf(n) >> NodesOf(n + 1)):<1> void = let
    val g0 = g
    val+ ~NODES(b0, cnt) = g0
    var b = b0
    val () = bufn_reserve(b, 64 * (cnt + 1))
    val () = bufn_set_len(b, 64 * (cnt + 1))
in
    g := NODES(b, cnt + 1)
end

fun nodes_clear{n:nat}(g: &NodesOf(n) >> NodesOf(0)):<!ntm,!wrt> void = let
    val g0 = g
    val+ ~NODES(b, _) = g0
    val () = bufn_set_len(b, 0)
in
    g := NODES(b, 0)
end

fn nodes_word{n,i,f:nat | i < n; f < 16}(g: !NodesOf(n), i: int(i), f: int(f)):<> I32 =
    case+ g of
    | @NODES(b, _) => let
            val v = bufn_get32(b, 16 * i + f)
        in
            fold@(g);
            v
        end

fun nodes_put{n,i,f:nat | i < n; f < 16}(
    g: !NodesOf(n),
    i: int(i),
    f: int(f),
    v: int
):<!ntm,!wrt> void =
    case+ g of
    | @NODES(b, _) => let
            val () = bufn_set32(b, 16 * i + f, v)
        in
            fold@(g)
        end
