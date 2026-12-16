(* Time as the shell read it from the monotonic clock: nanoseconds, never negative.

   Only src/ingress reads the clock (ingress_now). The shell hands the core an Instant
   (the time of the event or frame being handled), never the clock itself. Work that must
   not hold up a frame is a step with a work quota (lines, embeds), not a time budget: it
   does a bounded amount, leaves the rest pending, and the shell's frame loop runs the next
   step. No decision of the core depends on time read while it works.

   The profile's phase timers (core_runtime/performance.sats: performance_mark) read the
   clock inside the perf layer; their marks are telemetry and decide nothing. *)
typedef Instant = [n:nat] lint(n)
(* When something is due, on the same clock: an Instant plus a span. 0 or less: nothing is set. *)
typedef Deadline = [n:int] lint(n)
(* The same reading as whole seconds and the nanoseconds past them, for the shell's own
   int arithmetic on short spans (application work_rate): no lint operation needed. *)
stadef TICK_NANOS = 1000000000

typedef Tick = @{
    seconds = Nat,
    nanos = [n:nat | n < TICK_NANOS] int(n)
}
