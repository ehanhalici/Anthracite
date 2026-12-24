(* A text of the program given to a caller's room. *)
staload "mem.sats"

(* The bytes of text and a 0 behind them into the first n bytes of dst; false, and nothing written, when they do not
   fit there. *)
fun text_into{c,n:nat | n <= c}(text: !Buf, dst: !BufN(c), n: int(n)):<!wrt> bool
