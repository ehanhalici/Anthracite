staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"

typedef NormalizationOrderScalar = @{
    cp = int,
    start = int,
    finish = int,
    ccc = int
}

(* Class bytes are one per scalar (capacity c covers the t scalars). A span is
   [s, finish): finish is proven in (s, t]; the flag tells whether it is already
   in non-decreasing class order. *)
fun normalization_order_span{c,t,s:nat | t <= c; s < t}(
    classes: !BufN(c),
    t: int(t),
    s: int(s)
): [f:nat | s < f; f <= t] @(int(f), bool)
fun normalization_order_maximum{c,t:nat | t <= c}(
    classes: !BufN(c),
    t: int(t)
): [m:nat | m <= t] int(m)
(* Sorts the segment [s, s+z) of the n scalars by class (stable counting sort).
   The caller proves the segment inside the columns and the permutation
   capacity p covering z words. false: the stored counters or permutation words
   were inconsistent and the segment is rejected (the columns are then unspecified). *)
fun normalization_order_segment{n,c,p,s,z:nat | n <= c; s + z <= n; 4 * z <= p}(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !BufN(p),
    counters: !BufN(1024),
    s: int(s),
    z: int(z)
): bool
fun normalization_order_permute{n,c,p,s,z:nat | n <= c; s + z <= n; 4 * z <= p}(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !BufN(p),
    s: int(s),
    z: int(z)
): bool
