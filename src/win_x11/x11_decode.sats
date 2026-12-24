(* What the numbers of an X11 event mean. *)
staload "win/input.sats"

(* The modifiers of the unsigned word X reports the held keys in. *)
fun x11_mods_of(state: uint):<> Mods
