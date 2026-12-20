staload "mem.sats"
staload "foundation/arith.sats"
staload "airlock.sats"

(* The library takes a query window typed (start < count, 4 * count <= c); the tests hold count and
   start as plain ints and parse them here once, as the library did before: a negative count or start,
   a start at or past the count, or a count over the column is a no-match. *)
datavtype OtQueryWindow(c:int) =
    | {k,s:nat | s < k; 4 * k <= c; 4 * k <= SZ_MAX; c <= SZ_MAX} OtQueryWindowFits(c) of (
          int(k),
          int(s)
      )
    | OtQueryWindowOutside(c)

fun ot_query_window{c:nat}(input: !BufN(c), count: int, start: int): OtQueryWindow(c) = let
    val k = airlock_int(count)
    val s = airlock_int(start)
in
    if k < 0 then
        OtQueryWindowOutside()
    else if s < 0 then
        OtQueryWindowOutside()
    else if s >= k then
        OtQueryWindowOutside()
    else if k > 268435455 then
        OtQueryWindowOutside()
    else if 4 * k <= bufn_capacity(input) then
        OtQueryWindowFits(k, s)
    else
        OtQueryWindowOutside()
end
