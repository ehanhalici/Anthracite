staload "foundation/arith.sats"

(* The query holds n bytes inside its capacity c (n <= c, its indexed length);
   position p < n is therefore in range for every read, and n - p is the
   termination metric. *)
fun skip_ws{c,n,p:nat | p <= n; n <= c; c <= SZ_MAX} .<n-p>. (
    q: !BufN(c),
    n: int(n),
    p: int(p)
): [r:int | p <= r; r <= n] int(r) =
    if p < n then (
        if ile(bufn_get(q, p), CHAR_SPACE) then
            skip_ws(q, n, p + 1)
        else
            p
    ) else
        p
