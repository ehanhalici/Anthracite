(* Which links may leave the program. Pure: no call is made. *)

(* What a link is for the program that opens it. *)
datatype LinkKind =
    (* http:, https: or mailto:, in either case, and something behind it, no byte of which is a space or below one: it goes
       to a browser or a mail program *)
    | LinkOutside
    (* anything else: on Windows the same call starts programs, opens files and hands words to them *)
    | LinkRefused

fun link_kind(url: string):<> LinkKind
