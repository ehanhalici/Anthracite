(* What a call that opens something answers: a descriptor, or ~1 when it could not. *)
typedef FdRead = [d:int | d >= ~1] int(d)
(* An open descriptor. *)
typedef Fd = [d:nat] int(d)

(* The right to use the open descriptor d: a linear proof, erased at compile time. Only a call that opens
   gives one and only the call that closes takes it back, so on every path a descriptor is closed exactly
   once and none is used after that; code that forgets either does not type-check. *)
local
    dataview Descriptor(d:int) =
        | {d:nat} DescriptorOf(d) of ()
in
    viewdef FdHeld(d:int) = Descriptor(d)
end
