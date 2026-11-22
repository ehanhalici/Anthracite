fun mark_hidden_lines_with_fuel {c:nat}{recfuel:nat} .<recfuel>. (
  recfuel: int(recfuel), hidden: !BufN(c), line: int, finish: int
): void =
  if recursion_fuel_available(recfuel) then (
    if line >= finish then ()
    else let
      val () = bufn_set(hidden, airlock_below(line, bufn_capacity(hidden)), 1)
    in
      mark_hidden_lines_with_fuel(recfuel - 1, hidden, iadd(line, 1), finish)
    end
  ) else ()
