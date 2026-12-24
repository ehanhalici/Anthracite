%{#
#include <pthread.h>
#include <sched.h>
#include <stdlib.h>
#include <time.h>
#include <sys/mman.h>
%}

(* What the runtime kernel's part of the backend asks of a POSIX system, as it answers: the *_posix.dats of
   this directory read each answer once and nobody else imports this face. *)
staload "foundation/doc_pixel.sats"

fun os_getenv(name: string):<!ref> Stropt0 = "mac#getenv"

(* ---- Clocks (time.h) ---- *)

(* The number of a clock, one a system has or that of a thread's own: a clockid_t is an int. *)
typedef ClockNumber = [c:int | ~2147483648 <= c; c <= 2147483647] int(c)

macdef CLOCK_MONOTONIC = $extval(ClockNumber, "CLOCK_MONOTONIC")

(* A long, whatever it holds. *)
typedef AnyLong = [v:int | I64_MIN <= v; v <= I64_MAX] llint(v)

typedef ClockTime = $extype_struct "struct timespec" of {
    tv_sec = AnyLong,
    tv_nsec = AnyLong
}

(* What the clock shows: written when the answer is 0, and only then. The call writes its own room and
   nothing else, so a question that makes it is still one. *)
fun os_clock_gettime(
    clock: ClockNumber,
    time: &ClockTime? >> opt(ClockTime, r == 0)
):<!ref> #[r:int] int(r) = "mac#clock_gettime"
(* left is the_null_ptr: what is left of a wait that was cut short is not asked for. *)
fun os_nanosleep(length: &ClockTime, left: ptr):<!wrt> int = "mac#nanosleep"

(* ---- Threads (pthread.h) ---- *)

abst@ype PosixThread = $extype "pthread_t"
abst@ype ThreadAttributes = $extype "pthread_attr_t"

macdef PTHREAD_CREATE_DETACHED = $extval(int, "PTHREAD_CREATE_DETACHED")

(* Each of these answers 0 when it is done, and writes what it makes only then. *)
fun os_attributes_init(
    attributes: &ThreadAttributes? >> opt(ThreadAttributes, r == 0)
):<!wrt> #[r:int] int(r) = "mac#pthread_attr_init"
fun os_attributes_detached(
    attributes: &ThreadAttributes,
    state: int
):<!wrt> int = "mac#pthread_attr_setdetachstate"
fun os_attributes_destroy(
    attributes: &ThreadAttributes >> ThreadAttributes?
):<!wrt> int = "mac#pthread_attr_destroy"
(* attributes is the_null_ptr: a thread as the system makes them. *)
fun os_thread_create(
    thread: &PosixThread? >> opt(PosixThread, r == 0),
    attributes: ptr,
    body: (ptr) -<fun1> ptr,
    word: ptr
):<!wrt> #[r:int] int(r) = "mac#pthread_create"
fun os_thread_create_with(
    thread: &PosixThread? >> opt(PosixThread, r == 0),
    attributes: &ThreadAttributes,
    body: (ptr) -<fun1> ptr,
    word: ptr
):<!wrt> #[r:int] int(r) = "mac#pthread_create"
(* The clock of a thread's processor time. *)
fun os_thread_clock(
    thread: PosixThread,
    clock: &ClockNumber? >> opt(ClockNumber, r == 0)
):<!wrt> #[r:int] int(r) = "mac#pthread_getcpuclockid"
fun os_yield():<!wrt> int = "mac#sched_yield"

(* ---- Memory (sys/mman.h) ---- *)

(* What may be done with the bytes of a mapping. *)
macdef PROT_READ = $extval(uint, "PROT_READ")
macdef PROT_WRITE = $extval(uint, "PROT_WRITE")

(* Both answer 0 when it is done. *)
fun os_mprotect(start: ptr, bytes: llint, allowed: uint):<!wrt> int = "mac#mprotect"
fun os_munmap(start: ptr, bytes: llint):<!wrt> int = "mac#munmap"
(* The address offset bytes after start: the prelude's own addition, whose size_t C makes of the long. *)
fun address_after{o:nat}(start: ptr, offset: llint(o)):<> ptr = "mac#atspre_add_ptr_bsz"
