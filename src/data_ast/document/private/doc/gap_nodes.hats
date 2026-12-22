(* Everything below, and every later group of doc.dats, uses the proven + - * / % and ~
   (foundation/arith_strict.hats). *)
#include "foundation/arith_strict.hats"

(* A word of a line table: where the line starts, or such a place moved by an edit. The start of a
   line after the edit moves inside the text; the table does not prove that its lines are in order,
   so the range is that of the sum, and a word that is no size is reported when it is read
   (stored_size). *)
typedef LineWord = [v:int | ~SZ_MAX <= v; v <= 2 * SZ_MAX] int(v)

(* Store word i of a line table: the table is grown to hold it first (the capacity is then a
   static index), so the store is proven. The index is a line (below DOC_LINE_MAX = 2^28 - 1), so
   the room 4 * i + 4 is at most 2^30 - 4, a size. *)
fun word_store(b: &Buf >> _, i: DocLine, v: LineWord):<1> void = let
    val () = buf_index_var(b)
    val () = bufn_reserve(b, 4 * i + 4)
    val () = bufn_set32(b, i, v)
in
    buf_unindex_var(b)
end

(* The two indexed tables of the document owner.

   GapOf(t, lo): the text gap buffer. t is the text length, lo the physical
   position of the gap. The physical bytes in use are [0, t + hi - lo) and the
   constructor states that they lie inside the capacity m (lo <= hi, lo <= t),
   so the byte at p < t is physical p before the gap and p + hi - lo after it,
   both below m: doc_byte_at has no check.

   NodesOf(n): the node table, a typed array with room for c >= n records of a table of n
   nodes, so the record of node i < n is read with no check and its links are nodes of the table.
   A record beyond n is a blank one.

   The gap's capacity is a size (m <= SZ_MAX: it comes from bufn_reserve or bufn_capacity, whose
   results carry that bound) and the table's is at most DOC_NODE_MAX, so the text length t <= m and
   the node count n <= c are bounded by the storage itself: gap_bounds / nodes_bounds open the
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
    | {n,c:nat | n <= c; c <= DOC_NODE_MAX}{l:addr} NODES(n) of (
          arrayptr(NodeRec(n), l, c),
          int(c),
          int(n)
      )

prfn nodes_bounds{n:nat}(g: !NodesOf(n)): [n <= DOC_NODE_MAX] void =
    case+ g of
    | NODES(_, _, _) => ()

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

(* A stored word read back as a natural number. The code that writes these words never stores
   anything below the range; if one ever does, it is reported and read as 0, never passed on as a
   valid value. *)
fun stored_rejected(reason: string, what: string, v: int):<1> void =
    println!("event=stored_value status=rejected reason=", reason, " field=", what, " value=", v)

fun stored_nat{v:int}(what: string, v: int(v)):<1> [n:nat | n == max(v,0)] int(n) =
    if v >= 0 then
        v
    else let
        val () = stored_rejected("negative", what, v)
    in
        0
    end

(* A stored word read back as a size: a word outside 0 .. SZ_MAX is reported and read as 0. *)
fun stored_size{v:int}(
    what: string,
    v: int(v)
):<1> [s:nat | (s == v && s <= SZ_MAX) || (s == 0 && (v < 0 || v > SZ_MAX))] int(s) =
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

fn gap_hi{t,lo:nat}(g: !GapOf(t, lo)):<> [h:nat | lo <= h] int(h) =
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
macdef NODES_ROOM_INITIAL = 64
macdef NODES_ROOM_SPARE = 256
macdef DOC_NODE_ROOM = 16777215 (* DOC_NODE_MAX as a value *)

(* A record that links to nothing: one of any table. *)
fn node_blank():<> NodeRec(0) =
    @{
        kind = 0,
        start = 0,
        finish = 0,
        cstart = 0,
        cend = 0,
        depth = 0,
        parent = ~1,
        next_sib = ~1,
        first_child = ~1,
        subend = 0,
        aux = 0,
        flags = 0,
        collapsed = 0,
        hidden = 0,
        foldable = 0
    }

(* An empty table with room for c nodes. *)
fun nodes_make{c:nat | c <= DOC_NODE_MAX}(room: int(c)):<1> NodesOf(0) =
    NODES(mem_array_make_elt<NodeRec(0)>(i2sz(room), node_blank()), room, 0)

fun nodes_free{n:nat}(g: NodesOf(n)):<1> void = let
    val+ ~NODES(recs, room, _) = g
in
    mem_array_free(recs, i2sz(room))
end

fn nodes_count{n:nat}(g: !NodesOf(n)):<> int(n) = let
    val+ NODES(_, _, n) = g
in
    n
end

(* Room for one more node: a full table doubles. *)
fun nodes_room{n:nat | n < DOC_NODE_MAX}(g: NodesOf(n)):<1> [c:nat |
    n < c;
    c <= DOC_NODE_MAX
][l:addr] @(arrayptr(NodeRec(n), l, c), int(c), int(n)) = let
    val+ ~NODES{n,c}(recs, room, cnt) = g
in
    if cnt < room then
        @(recs, room, cnt)
    else let
        val wider = max(NODES_ROOM_INITIAL, min(room + room, DOC_NODE_ROOM))
        val grown = mem_array_grow<NodeRec(n)>(recs, i2sz(room), i2sz(wider), node_blank())
    in
        @(grown, wider, cnt)
    end
end

(* The record of the new node n, which may already name itself. *)
fun nodes_push{n:nat | n < DOC_NODE_MAX}(
    g: &NodesOf(n) >> NodesOf(n + 1),
    row: NodeRec(n + 1)
):<1> void = let
    val @(recs, room, cnt) = nodes_room(g)
    val () = arrayptr_set_at_gint<NodeRec(n+1)>(recs, cnt, row)
in
    g := NODES(recs, room, cnt + 1)
end

(* The table emptied, its room kept. *)
fun nodes_clear{n:nat}(g: &NodesOf(n) >> NodesOf(0)):<1> void = let
    val+ ~NODES(recs, room, _) = g
    val () = mem_array_free(recs, i2sz(room))
in
    g := nodes_make(room)
end

fn nodes_get{n,i:nat | i < n}(g: !NodesOf(n), i: int(i)):<!ntm> NodeRec(n) = let
    val+ NODES(recs, _, _) = g
in
    arrayptr_get_at<NodeRec(n)>(recs, i2sz(i))
end

fn nodes_set{n,i:nat | i < n}(g: !NodesOf(n), i: int(i), row: NodeRec(n)):<!ntm,!wrt> void = let
    val+ NODES(recs, _, _) = g
in
    arrayptr_set_at<NodeRec(n)>(recs, i2sz(i), row)
end
