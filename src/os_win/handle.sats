(* The handles of Windows (files, events, threads, lists of a directory), and the right to use an open one: a linear
   proof, erased at compile time. Only a call that opens gives one and only the call that closes takes it back,
   so on every path a handle is closed exactly once and none is used after that. *)
absview Held(l:addr)

(* What a call that opens something answers, when null says that it could not. *)
typedef MaybeHandle = [l:agez] ptr(l)
