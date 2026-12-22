(* The one binary search over the rows of a table sorted by key (a template, no closure). The caller
   implements bsearch_rows$order: where the key x lies against row i (SortedBefore: below row i,
   SortedAfter: above it, SortedHere: row i holds it), reading the table it lent as env and aux
   (aux: a second column of a table kept in two, or any value beside a table kept in one). The
   search owns the measure hi - lo and the middle lo <= mid < hi; the bound of the row it reads is
   the caller's: fit(n) is the caller's proof that its table holds n rows, from which its order
   proves its read of row i < n. ROWS_HELD(need, have) is the usual fit: the words or bytes n rows
   need lie inside what the table has. The arithmetic is the proven one whether or not the
   including file is strict. *)
#ifndef ANTHRACITE_FOUNDATION_SORTED_SEARCH_HATS
#define ANTHRACITE_FOUNDATION_SORTED_SEARCH_HATS

staload "airlock.sats"
staload "foundation/arith.sats"

datatype SortedOrder =
      SortedBefore
    | SortedAfter
    | SortedHere

dataprop ROWS_HELD(int,int) =
    {need,have:int | need <= have} ROWS_HELD(need, have)

(* A key, as the searched tables hold it: a code point, or a scalar's first and last row. *)
typedef SortedKey = Nat

(* The order of x against a row of one key (as its table stores it: some keep raw words). *)
fn sorted_order_key(x: SortedKey, key: int):<> SortedOrder =
    if x < key then
        SortedBefore()
    else if x > key then
        SortedAfter()
    else
        SortedHere()

(* The order of x against a row of the keys first .. last. *)
fn sorted_order_span(x: SortedKey, first: SortedKey, last: SortedKey):<> SortedOrder =
    if x < first then
        SortedBefore()
    else if x > last then
        SortedAfter()
    else
        SortedHere()

extern fun{env,aux:vt@ype}{fit:int -> prop} bsearch_rows$order{n,i:nat | i < n}(
    pf: fit(n) | env: !env,
    aux: !aux,
    i: int(i),
    x: SortedKey
):<1> SortedOrder

(* The row of [lo, hi) that holds x, ~1 when none does (a table holds at most SZ_MAX rows). *)
fun{env,aux:vt@ype}{fit:int -> prop} bsearch_rows
    {n:nat | n <= SZ_MAX}
    {lo,hi:nat | lo <= hi; hi <= n}
    .<hi-lo>.
(
    pf: fit(n) | env: !env,
    aux: !aux,
    x: SortedKey,
    lo: int(lo),
    hi: int(hi)
):<1> [k:int | ~1 <= k; k < n] int(k) =
    if lo >= hi then
        arith_neg(1)
    else let
        val mid = arith_add(lo, arith_ndiv(arith_sub(hi, lo), 2))
    in
        case+ bsearch_rows$order<env,aux><fit>(pf | env, aux, mid, x) of
        | SortedBefore() => bsearch_rows<env,aux><fit>(pf | env, aux, x, lo, mid)
        | SortedAfter() => bsearch_rows<env,aux><fit>(pf | env, aux, x, arith_add(mid, 1), hi)
        | SortedHere() => mid
    end

#endif
