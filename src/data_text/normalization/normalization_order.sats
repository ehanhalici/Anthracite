staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"

typedef NormalizationOrderScalar = @{
    cp = int,
    start = int,
    finish = int,
    ccc = int
}

(* A counting-sort counter or permutation slot: a position inside a text (at most
   NORMALIZATION_TEXT_BOUND scalars). *)
typedef NormSlot = [k:nat | k <= NORMALIZATION_TEXT_BOUND] int(k)
vtypedef NormSlots(l:addr,n:int) = arrayptr(NormSlot, l, n)

(* Class bytes are one per scalar (capacity c covers the t scalars). A span is
   [s, finish): finish is proven in (s, t]; the flag tells whether it is already
   in non-decreasing class order. *)
fn normalization_order_span{c,t,s:nat | t <= c; s < t; t <= NORMALIZATION_TEXT_BOUND}(
    classes: !BufN(c),
    t: int(t),
    s: int(s)
):<1> [f:nat | s < f; f <= t] @(int(f), bool)
(* Whether some span of the t scalars is out of class order (a permutation is then needed). *)
fun normalization_order_needed{c,t:nat | t <= c; t <= NORMALIZATION_TEXT_BOUND}(
    classes: !BufN(c),
    t: int(t)
):<1> bool
(* Sorts the segment [s, s+z) of the n scalars by class (stable counting sort).
   The caller proves the segment inside the columns and the permutation
   covering z slots. false: the stored counters or permutation slots were inconsistent and the
   segment is rejected (the columns are then unspecified). *)
fun normalization_order_segment
    {n,c,s,z,pn:nat | n <= c; s + z <= n; z <= pn; n <= NORMALIZATION_TEXT_BOUND}
    {lp,lc:addr}
(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    counters: !NormSlots(lc, 256),
    s: int(s),
    z: int(z)
):<!wrt> bool
fun normalization_order_permute
    {n,c,s,z,pn:nat | n <= c; s + z <= n; z <= pn; n <= NORMALIZATION_TEXT_BOUND}
    {lp:addr}
(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    s: int(s),
    z: int(z)
):<!wrt> bool
