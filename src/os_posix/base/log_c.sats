%{#
#include <pthread.h>
#include <unistd.h>

/* The lock of the log line. Not static: a second unit that takes in this face does not link. */
pthread_mutex_t anth_log_mutex = PTHREAD_MUTEX_INITIALIZER;
%}

(* The error stream as a POSIX system has it, and the lock its lines are written under: log_posix.dats
   alone imports this face. *)

abst@ype LogMutex = $extype "pthread_mutex_t *"

macdef LOG_MUTEX = $extval(LogMutex, "&anth_log_mutex")

(* The lock is held: only taking it gives this, and giving it back uses it up. *)
absview LogHeld

(* Both answer 0: an error is a lock that was never made or is another thread's. *)
fun os_log_lock(mutex: LogMutex):<!wrt>(LogHeld | int) = "mac#pthread_mutex_lock"
fun os_log_unlock(held: LogHeld | mutex: LogMutex):<!wrt> int = "mac#pthread_mutex_unlock"

macdef STDERR_FILENO = $extval(int, "STDERR_FILENO")

(* 1 for a terminal. *)
fun os_isatty(fd: int):<!wrt> int = "mac#isatty"
(* How many of the count bytes at start were written, or below 0 when none could be; start is in the n
   bytes at l, and so is all it writes. *)
fun os_write_log{l:addr}{n,o,k:nat | o + k <= n}(
    bytes: !array_v(char, l, n) | fd: int,
    start: ptr(l + o * sizeof(char)),
    count: size_t(k)
):<!wrt> ssize_t = "mac#write"
