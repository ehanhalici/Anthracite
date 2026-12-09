(* Time as the shell read it from the monotonic clock: nanoseconds, never negative.

   Only src/ingress reads the clock (ingress_now). The shell hands the core an Instant
   (the time of the event or frame being handled), never the clock itself. Work that must
   not hold up a frame is a step with a work quota (lines, embeds), not a time budget: it
   does a bounded amount, leaves the rest pending, and the shell's frame loop runs the next
   step. No decision of the core depends on time read while it works.

   A Clock (a time source ingress_clock made) remains only for the profile's phase timers
   (core_runtime/performance.sats: performance_mark): it reaches the core through the
   renderer (rend_clock) and the document (doc_clock) and is read only while profiling.
   A Clock reads the monotonic clock and nothing else; it is not the Ingress capability
   and opens no other door. *)
typedef Instant = [n:nat] lint(n)
(* The same reading as whole seconds and the nanoseconds past them, for the shell's own
   int arithmetic on short spans (application work_rate): no lint operation needed. *)
stadef TICK_NANOS = 1000000000

typedef Tick = @{
    seconds = Nat,
    nanos = [n:nat | n < TICK_NANOS] int(n)
}

typedef Clock = () -<fun1> Instant
