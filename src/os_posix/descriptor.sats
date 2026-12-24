(* What a call that opens something answers: a descriptor, or ~1 when it could not. *)
typedef FdRead = [d:int | d >= ~1] int(d)
(* An open descriptor. *)
typedef Fd = [d:nat] int(d)
