(* Threads and the clocks they are timed by, for the runtime kernel (core_runtime/kernel). Implemented by
   the backend of the operating system, in the part linked into every program (its base directory).
   Nothing here allocates or logs. *)
staload "foundation/doc_pixel.sats"

(* Whether a thread was started. *)
datatype ThreadAnswer(bool) =
    | ThreadStarted(true) of ()
    | ThreadRefused(false) of ()

(* What a thread runs: it is handed the word it was started with, and nobody asks for its answer. *)
typedef ThreadBody = (ptr) -<fun1> ptr

(* By what the system tells a started thread's processor time: the number of a clock, or a handle of 32
   bits. 0 is none, for a thread whose time the system does not tell. *)
typedef ThreadTimer = [t:int | ~2147483648 <= t; t <= 2147483647] llint(t)

(* Starts a thread that runs for as long as the program does; timer is written when it started, and only
   then. *)
fun thread_start(
    body: ThreadBody,
    word: ptr,
    timer: &ThreadTimer? >> opt(ThreadTimer, b)
):<!wrt> #[b:bool] ThreadAnswer(b)
(* Starts a thread that ends when its work is done and leaves nothing behind. *)
fun thread_start_detached(body: ThreadBody, word: ptr):<!wrt> [b:bool] ThreadAnswer(b)

(* A time in nanoseconds. *)
typedef Nanoseconds = [v:nat | v <= I64_MAX] llint(v)

(* The processor time a started thread has used; 0 when the system does not tell. *)
fun thread_time(timer: ThreadTimer):<!ref> Nanoseconds
(* The clock that only goes forward, from a start the system chose; 0 when it cannot be read. *)
fun monotonic_time():<!ref> Nanoseconds

(* Lets another thread have this one's processor, if one waits for it. *)
fun thread_yield():<!wrt> void
(* Stops this thread for a while: 0, or ~1 when the wait was cut short. *)
fun thread_pause(microseconds: Nat):<!wrt> [r:int | ~1 <= r; r <= 0] int(r)
