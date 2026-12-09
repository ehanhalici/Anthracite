(* The renderer's one parse of a span it is given as two plain ints: node positions are stored
   words (ByteOffset) and the spans built from them are plain sums, so a walk over the text or
   the node table reads its span once here, against the size of that table. *)

(* A span [start, finish) of a table of n entries: 0 <= start <= finish <= n, or both ends ~1
   when the span given is not one (a negative start, an end before its start, an end past n). *)
typedef SpanIn(n:int) = [s,f:int | ~1 <= s; s <= f; f <= n] @{
    start = int(s),
    finish = int(f)
}

fun span_in{n:nat}(n: int(n), p: int, e: int): SpanIn(n) = let
    val s = airlock_int(p)
    val f = airlock_int(e)
in
    if s >= 0 then (
        if s <= f then (
            if f <= n then
                @{start = s, finish = f}
            else
                @{start = ~1, finish = ~1}
        ) else
            @{start = ~1, finish = ~1}
    ) else
        @{start = ~1, finish = ~1}
end

(* A natural quotient by a positive divisor is natural and at most the dividend (prelude DIVMOD lemmas). *)
prfn quotient_le{x,y:int | x >= 0; y >= 1}(): [0 <= ndiv(x,y); ndiv(x,y) <= x] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval [e:int] pe = mul_istot{q,y - 1}()
    prval () = mul_nat_nat_nat(pe)
    prval p1 = mul_make{q,1}()
    prval pall = mul_distribute(pe, p1)
    prval () = mul_isfun(pall, pq)
in
end
