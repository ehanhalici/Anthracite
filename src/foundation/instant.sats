(* Time as the shell read it from the monotonic clock: nanoseconds, never negative.

   Only src/ingress reads the clock (ingress_now). The shell hands the core an Instant
   (the time of the event or frame being handled), never the clock itself. Work that must
   not hold up a frame is a step with a work quota (lines, embeds), not a time budget: it
   does a bounded amount, leaves the rest pending, and the shell's frame loop runs the next
   step. No decision of the core depends on time read while it works.

   The profile's phase timers (core_runtime/performance.sats: performance_mark) read the
   clock inside the perf layer; their marks are telemetry and decide nothing.

   The values are 64-bit llint with static bounds (user-approved, 2026-12-17): an Instant is at
   most 2^62 ns (about 146 years of uptime; the clock reading is built from at most 2^31 - 1
   whole seconds, below it), a span at most 2^60 ns, and a deadline an Instant plus a span, or
   ~1. Every sum and difference of them then fits a signed 64-bit llint, so their arithmetic is
   the proven one of foundation/doc_pixel_ops.hats. *)
stadef INSTANT_MAX = 4611686018427387904
stadef SPAN_MAX = 1152921504606846976
typedef Instant = [n:nat | n <= INSTANT_MAX] llint(n)
(* A duration in nanoseconds (a delay, a flash length). *)
typedef Duration = [n:nat | n <= SPAN_MAX] llint(n)
(* When something is due, on the same clock: an Instant plus a span. 0 or less: nothing is set. *)
typedef Deadline = [n:int | ~1 <= n; n <= INSTANT_MAX + SPAN_MAX] llint(n)
(* The same reading as whole seconds and the nanoseconds past them, for the shell's own
   int arithmetic on short spans (application work_rate): no lint operation needed. *)
stadef TICK_NANOS = 1000000000
stadef TICK_SECONDS_MAX = 2147483647

typedef Tick = @{
    seconds = [s:nat | s <= TICK_SECONDS_MAX] int(s),
    nanos = [n:nat | n < TICK_NANOS] int(n)
}

(* How long a wait may last: milliseconds, 0 not at all, ~1 until something happens. *)
typedef WaitMs = [m:int | m >= ~1] int(m)
