#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "data_ast/document/doc.sats"
staload "data_text/utf8/utf8.sats"
staload "flag.sats"

(* Every + - on int below proves that its result fits: positions are at most the text length,
   a size (doc_text_len). *)
#include "foundation/arith_strict.hats"

(* The walks below stay inside [0, l) with l <= t (the text length): a limit past
   the end of the text is the end of the text. *)
fn byte_at{n,t:nat}{o,l,r:nat | o < l; l <= t}(
    d: !DocOf(n, t),
    l: int(l),
    offset: int(o),
    relative: int(r)
):<!ntm> [v:nat | v < 256] int(v) = let
    prval () = doc_bounds(d)
in
    if relative < l - offset then
        doc_byte_at(d, offset + relative)
    else
        0
end

fun next{n,t:nat}{o,l:nat | o < l; l <= t}(
    d: !DocOf(n, t),
    offset: int(o),
    l: int(l)
):<!ntm> [k:int | o < k; k <= l] int(k) = let
    val [a:int] size = utf8_window_size(l, offset)
    val window: Utf8WindowOf(a) = @{
        available = size,
        first = doc_byte_at(d, offset),
        second = byte_at(d, l, offset, 1),
        third = byte_at(d, l, offset, 2),
        fourth = byte_at(d, l, offset, 3)
    }
    val step = utf8_window_advance(window, l, offset)
in
    step.next
end

implement doc_cp_end(d, p, e) = next(d, p, e)

implement doc_cp_next(d, i) = let
    val len = doc_text_len(d)
in
    if i >= len then len else next(d, i, len)
end

(* The tail of up to four bytes before an offset above zero, read from the document. *)
fn tail_byte{n,t:nat}{o,a,k:nat | o <= t; a <= o}(
    d: !DocOf(n, t),
    offset: int(o),
    size: int(a),
    k: int(k)
):<!ntm> [v:nat | v < 256] int(v) =
    if k > size then
        0
    else if k >= 1 then
        doc_byte_at(d, offset - k)
    else
        0

implement doc_cp_prev(d, i) =
    if i = 0 then
        0
    else let
        val [a:int] size = utf8_tail_size(i)
        val tail: Utf8TailOf(a) = @{
            available = size,
            one = tail_byte(d, i, size, 1),
            two = tail_byte(d, i, size, 2),
            three = tail_byte(d, i, size, 3),
            four = tail_byte(d, i, size, 4)
        }
    in
        utf8_retreat(tail, i)
    end

(* Each step consumes at least one byte, so the bytes left (l - p) bound the steps; the
   steps taken k are at most the bytes walked, so k + 1 fits. The walk stops after count
   steps (count <= 0: none) or at the limit. *)
fun advance{n,t:nat}{l,p,k:nat | p <= l; l <= t; k <= p} .<l-p>. (
    d: !DocOf(n, t),
    l: int(l),
    p: int(p),
    k: int(k),
    count: int
):<1> [r:nat | p <= r; r <= l] int(r) = let
    prval () = doc_bounds(d)
in
    if ige(k, count) then
        p
    else if p < l then
        advance(d, l, next(d, p, l), k + 1, count)
    else
        p
end

(* From a start s: the steps taken c are at most the bytes walked p - s, so the count is at most
   the bytes l - s of the walk. *)
fun count{n,t:nat}{s,l,p,c:nat | s <= p; p <= l; l <= t; c <= p - s} .<l-p>. (
    d: !DocOf(n, t),
    from: int(s),
    l: int(l),
    p: int(p),
    total: int(c)
):<!ntm> [r:nat | r <= l - s] int(r) = let
    prval () = doc_bounds(d)
in
    if p < l then
        count(d, from, l, next(d, p, l), total + 1)
    else
        total
end

implement doc_advance_cps(d, st, en, k) =
    if k <= 0 then
        st
    else if st < en then
        advance(d, en, st, 0, k)
    else
        st

implement doc_codepoints(d, st, en) = if st < en then count(d, st, en, st, 0) else 0

implement doc_codepoints_span(d, st, en) = let
    prval () = doc_bounds(d)
in
    if st < en then count(d, st, en, st, 0) else 0
end

(* Each step visits one of the n nodes. *)
fun reveal_loop{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    off: int
):<1> void =
    if i >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val () =
            if is_on(doc_node_collapsed_at(d, i))
                andalso ige(off, doc_node_fold_body_start_at(d, i))
                andalso ilt(off, doc_node_fold_end_at(d, i))
            then
                doc_toggle(d, i)
            else
                ()
    in
        reveal_loop(d, n, i + 1, off)
    end

implement doc_reveal(d, off) = reveal_loop(d, doc_node_count(d), 0, off)
