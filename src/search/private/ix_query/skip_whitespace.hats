(* left = n - p bytes remain; each step consumes one. *)
fun skip_ws_left{k:nat} .<k>. (left: int(k), q: !Buf, p: int): int =
  if left = 0 then p
  else if ile(buf_get(q, p), CHAR_SPACE) then skip_ws_left(left - 1, q, iadd(p, 1))
  else p

fun skip_ws(q: !Buf, p: int, n: int): int =
  skip_ws_left(airlock_nat(imax(0, isub(n, p))), q, p)
