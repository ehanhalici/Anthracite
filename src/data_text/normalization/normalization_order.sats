staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"

typedef NormalizationOrderScalar = @{
    cp = UnicodeScalar,
    start = SourceOffset,
    finish = SourceOffset,
    ccc = NormCcc
}

(* A counting-sort counter or permutation slot: a position inside a text. *)
typedef NormSlot = [k:nat | k <= SCALAR_TEXT_LIMIT] int(k)
vtypedef NormSlots(l:addr,n:int) = arrayptr(NormSlot, l, n)

(* Class bytes are one per scalar (capacity c covers the t scalars). A span is
   [s, finish): finish is proven in (s, t]; the flag tells whether it is already
   in non-decreasing class order. *)
fn normalization_order_span{c,t,s:nat | t <= c; s < t; t <= SCALAR_TEXT_LIMIT}(
    classes: !BufN(c),
    t: int(t),
    s: int(s)
):<1> [f:nat | s < f; f <= t] @(int(f), bool)
(* Whether some span of the t scalars is out of class order (a permutation is then needed). *)
fun normalization_order_needed{c,t:nat | t <= c; t <= SCALAR_TEXT_LIMIT}(
    classes: !BufN(c),
    t: int(t)
):<1> bool
(* Sorts the segment [s, s+z) of the n scalars by class (stable counting sort).
   The caller proves the segment inside the text and the permutation
   covering z slots. false: the stored counters or permutation slots were inconsistent and the
   segment is rejected (the text is then unspecified). *)
fun normalization_order_segment
    {n,c,s,z,pn:nat | n <= c; s + z <= n; z <= pn; n <= SCALAR_TEXT_LIMIT}
    {lp,lc:addr}
(
    text: !ScalarTextOf(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    counters: !NormSlots(lc, 256),
    s: int(s),
    z: int(z)
):<!wrt> bool
fun normalization_order_permute
    {n,c,s,z,pn:nat | n <= c; s + z <= n; z <= pn; n <= SCALAR_TEXT_LIMIT}
    {lp:addr}
(
    text: !ScalarTextOf(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    s: int(s),
    z: int(z)
):<!wrt> bool
