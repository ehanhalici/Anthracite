(* Time as the shell read it from the monotonic clock: nanoseconds, never negative.

   Only src/ingress reads the clock (ingress_now). The shell hands the core an Instant
   (the time of the event or frame being handled), never the clock itself, except for
   the core loops that keep a time budget while they work (a frame's background
   shaping, its embed work): those receive a Clock, a time source ingress_clock made.
   A Clock reads the monotonic clock and nothing else; it is not the Ingress capability
   and opens no other door. *)
typedef Instant = [n:nat] lint(n)
typedef Clock = () -<fun1> Instant
