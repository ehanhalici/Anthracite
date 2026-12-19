staload "flag.sats"
staload "foundation/instant.sats"

(* One line per presented frame when on (the switch ANTHRACITE_TRACE_FRAMES, read once by
   the event loop through ingress): its time from started to finished. *)
fun frame_trace(on: Toggle, started: Instant, finished: Instant):<1> void
