(* The renderer's one parse of a span it is given: node positions are stored
   32 bit words, not yet known to lie in the text, so a walk over the text or
   the node table reads its span once here, against the size of that table. *)

(* A span [start, finish) of a table of n entries: 0 <= start <= finish <= n, or both ends ~1
   when the span given is not one (a negative start, an end before its start, an end past n). *)
typedef SpanIn(n:int) = [s,f:int | ~1 <= s; s <= f; f <= n] @{
    start = int(s),
    finish = int(f)
}

fn span_in{n:nat}{s,f:int}(n: int(n), s: int(s), f: int(f)):<> SpanIn(n) =
    if s < 0 then
        @{start = ~1, finish = ~1}
    else if s > f then
        @{start = ~1, finish = ~1}
    else if f <= n then
        @{start = s, finish = f}
    else
        @{start = ~1, finish = ~1}

(* The bytes [p + i, p + k) of the text into positions i.. of the buffer, whose capacity holds k. *)
fun slice_copy{nD1,tD1,m:nat}{p,k,i:nat | i <= k; k <= m; p + k <= tD1} .<k-i>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    k: int(k),
    i: int(i),
    tb: !BufN(m)
):<!ntm,!wrt> void =
    if i < k then let
        prval () = doc_bounds(d)
        val () = bufn_set(tb, i, doc_byte_at(d, p + i))
    in
        slice_copy(d, p, k, i + 1, tb)
    end else
        ()

(* The first cap bytes of [p, e) of the text, or all of them when fewer, as the whole content of the
   buffer. The buffer grows to hold them. *)
fn doc_slice_head{nD1,tD1,c:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    cap: int(c),
    tb: &Buf >> _
):<1> void = let
    prval () = doc_bounds(d)
    val k = (if e - p > cap then cap else e - p): [k:nat | k <= c; k <= e - p] int(k)
    val () = buf_index_var(tb)
    val () = bufn_reserve(tb, k)
    val () = slice_copy(d, p, k, 0, tb)
    val () = bufn_set_len(tb, k)
in
    buf_unindex_var(tb)
end

#include "foundation/quotient.hats"
