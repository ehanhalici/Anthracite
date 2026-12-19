staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/utf8/utf8.sats"

(* The scalars of a length l: every scalar consumes at least one byte, so count <= l. *)
typedef Utf8MeasureOf(l:int) = [n,e:nat | e <= n; n <= l] @{
    count = int(n),
    errors = int(e)
}

typedef Utf8UnitFrom(o:int,m:int) = [k:int; x:nat | o < k; k <= m; x <= 1] @{
    cp = Utf8Value,
    next = int(k),
    errors = int(x)
}

fun utf8_unit_of{o:nat}{m:int}(step: Utf8Advance(o, m)):<> Utf8UnitFrom(o, m)
fun utf8_measure{l:nat | l <= SZ_MAX}(source: !Buf, length: int(l)):<1> Utf8MeasureOf(l)
(* count scalars into three columns that hold 4*count bytes each; false when
   the stored scalars do not cover the length exactly (never for a measured length: the two
   passes decode the same bytes, a fact about the buffer's contents the types do not hold). *)
fun utf8_store{l,a,b,c,n:nat | l <= SZ_MAX; n <= l; 4 * n <= a; 4 * n <= b; 4 * n <= c}(
    source: !Buf,
    length: int(l),
    values: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    count: int(n)
):<1> bool
fun utf8_step_of{o:nat}{m:int}(step: Utf8Advance(o, m), offset: int(o)):<> Utf8Step
