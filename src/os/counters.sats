(* The counters a processor keeps of its own work, for the worker pool's measurements
   (core_runtime/kernel/workers.dats). Implemented by the backend of the operating system, in the part
   linked into every program (its base directory). A system without them, or one that does not let a
   program read them, gives none, and nothing else differs. *)
staload "foundation/doc_pixel.sats"

(* What a counter counts. *)
datatype CounterEvent =
    | CountCycles of ()
    | CountInstructions of ()
    | CountCacheMisses of ()

(* A counter of the thread that opened it, for as long as the program runs. *)
typedef Counter = [c:nat] int(c)
(* ~1 for one the system did not give. *)
typedef MaybeCounter = [c:int | c >= ~1] int(c)

(* A counter of what the calling thread does outside the system's own code; it stands still until it is
   started. *)
fun counter_open(event: CounterEvent):<!wrt> MaybeCounter
(* From here on it counts, or stands still again; what it has counted stays. *)
fun counter_start(counter: Counter):<!wrt> void
fun counter_stop(counter: Counter):<!wrt> void
(* What it has counted since it was opened; 0 when it cannot be read. *)
fun counter_value(counter: Counter):<!ref> [v:nat | v <= I64_MAX] llint(v)
