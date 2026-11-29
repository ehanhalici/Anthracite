staload "mem.sats"
staload "data_text/utf8/utf8.sats"

typedef Utf8Measure = [n,e:nat | e <= n] @{
    count = int(n),
    errors = int(e)
}

typedef Utf8UnitFrom(o:int,m:int) = [k:int; x:nat | o < k; k <= m; x <= 1] @{
    cp = int,
    next = int(k),
    errors = int(x)
}

fun utf8_unit_of{o:nat}{m:int}(step: Utf8Advance(o, m)): Utf8UnitFrom(o, m)
fun utf8_measure{l:nat}(source: !Buf, length: int(l)): Utf8Measure
(* count scalars into three columns that hold 4*count bytes each; false when
   the stored scalars do not cover the length exactly (never for a measured length). *)
fun utf8_store{l,a,b,c,n:nat | 4 * n <= a; 4 * n <= b; 4 * n <= c}(
    source: !Buf,
    length: int(l),
    values: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    count: int(n)
): bool
fun utf8_step_of{o:nat}{m:int}(step: Utf8Advance(o, m), offset: int(o)): Utf8Step
