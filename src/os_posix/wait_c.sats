%{#
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <unistd.h>

/* The cells of the ask to end: whether it came, and the ends of the pipe that ends a wait when it does (-1:
   there is none). Not static: a second unit that takes in this face does not link. */
volatile sig_atomic_t anth_stop_asked, anth_stop_told = -1;
int anth_stop_heard = -1;
typedef void (*anth_stop_handler)(int);
static inline void anth_stop_ask(void) { anth_stop_asked = 1; }
static inline void anth_stop_ends_are(int told, int heard) { anth_stop_told = told; anth_stop_heard = heard; }
static inline int anth_hold_none(struct sigaction *action) { return sigemptyset(&action->sa_mask); }
%}

(* The signals that end a program, what is done when one comes, and poll(2): wait_posix.dats alone
   imports this face. *)

(* ---- Signals (signal.h) ---- *)

abst@ype SignalNumber = $extype "int"

macdef SIGINT = $extval(SignalNumber, "SIGINT")
macdef SIGTERM = $extval(SignalNumber, "SIGTERM")
macdef SIGHUP = $extval(SignalNumber, "SIGHUP")
macdef SIGQUIT = $extval(SignalNumber, "SIGQUIT")
(* A write into a pipe nobody reads any more. *)
macdef SIGPIPE = $extval(SignalNumber, "SIGPIPE")

abst@ype SignalHandler = $extype "anth_stop_handler"

(* sa_flags 0: a call that waits comes back when a signal was handled. The third field, sa_mask, has a type
   each system makes for itself: os_hold_none sets it. *)
typedef SignalAction = $extype_struct "struct sigaction" of {
    sa_handler = SignalHandler,
    sa_flags = int(0)
}

(* What runs when a signal comes, on any thread and in the middle of anything: it may touch the cells and
   make no call but one that is safe there (write is). *)
fun stop_noted(signal: int): void = "ext#anth_stop_note"

macdef STOP_NOTED = $extval(SignalHandler, "anth_stop_note")

(* Nothing is to be done: the write that raised it answers an error. *)
fun pipe_broken(signal: int): void = "ext#anth_pipe_broken"

macdef PIPE_BROKEN = $extval(SignalHandler, "anth_pipe_broken")

(* No signal is held back while the handler runs. *)
fun os_hold_none(action: &SignalAction):<!wrt> int = "mac#anth_hold_none"
(* old is the_null_ptr: what was done before is not asked for. *)
fun os_sigaction(signal: SignalNumber, action: &SignalAction, old: ptr):<!wrt> int = "mac#sigaction"

(* ---- The ask to end ---- *)

macdef stop_asked_now = $extval(int, "anth_stop_asked")
macdef stop_told_now = $extval(int, "anth_stop_told")
macdef stop_heard_now = $extval(int, "anth_stop_heard")

fun stop_ask():<!wrt> void = "mac#anth_stop_ask"
fun stop_ends_are(told: int, heard: int):<!wrt> void = "mac#anth_stop_ends_are"

(* 0 when it made one: the end to read is the first, the end to write the second. *)
fun os_pipe(ends: &(@[int][2]) >> _):<!wrt> int = "mac#pipe"

macdef F_SETFD = $extval(int, "F_SETFD")
macdef FD_CLOEXEC = $extval(int, "FD_CLOEXEC")

fun os_descriptor_flag(fd: int, command: int, flag: int):<!wrt> int = "mac#fcntl"
fun os_write_text{n,k:nat | k <= n}(
    fd: int,
    text: string(n),
    k: size_t(k)
):<!wrt> ssize_t = "mac#write"

(* ---- Waiting (poll.h) ---- *)

typedef AnyInt = [n:int] int(n)

macdef POLLIN = $extval(AnyInt, "POLLIN")
macdef POLLOUT = $extval(AnyInt, "POLLOUT")
macdef POLLIN_OR_OUT = $extval(AnyInt, "(POLLIN | POLLOUT)")
macdef POLLERR = $extval(uint, "POLLERR")
macdef POLLHUP = $extval(uint, "POLLHUP")
macdef POLLNVAL = $extval(uint, "POLLNVAL")

typedef PollFd = $extype_struct "struct pollfd" of {
    fd = AnyInt,
    events = AnyInt,
    revents = AnyInt
}

(* Sleeps until one of the n has something to tell, at most ms milliseconds (below 0: as long as it takes):
   how many have, below 0 when a signal or an error broke it off. One with a negative fd is not asked. The bound: the
   count is 32 bits wide on Android, 64 elsewhere. *)
fun os_poll{n:nat | n <= 1024}(
    fds: &(@[PollFd][n]) >> _,
    n: ulint(n),
    ms: int
):<!wrt> int = "mac#poll"
