%{#
#include <poll.h>
#include <signal.h>

/* The one flag of the program, and the handler that sets it: a handler may touch nothing else. Not static:
   a second unit that takes in this face does not link. */
volatile sig_atomic_t anth_stop_asked;
void anth_stop_note(int signal) { (void)signal; anth_stop_asked = 1; }
typedef void (*anth_stop_handler)(int);
static inline int anth_hold_none(struct sigaction *action) { return sigemptyset(&action->sa_mask); }
%}

(* The signals that ask a program to end, what is done when one comes, and poll(2): wait_posix.dats alone
   imports this face. *)

abst@ype SignalNumber = $extype "int"

macdef SIGINT = $extval(SignalNumber, "SIGINT")
macdef SIGTERM = $extval(SignalNumber, "SIGTERM")
macdef SIGHUP = $extval(SignalNumber, "SIGHUP")
macdef SIGQUIT = $extval(SignalNumber, "SIGQUIT")

abst@ype SignalHandler = $extype "anth_stop_handler"

(* sa_flags 0: a call that waits comes back when a signal was handled. The third field, sa_mask, has a type
   each system makes for itself: os_hold_none sets it. *)
typedef SignalAction = $extype_struct "struct sigaction" of {
    sa_handler = SignalHandler,
    sa_flags = int(0)
}

macdef STOP_NOTE = $extval(SignalHandler, "anth_stop_note")
macdef stop_asked_now = $extval(int, "anth_stop_asked")

(* No signal is held back while the handler runs. *)
fun os_hold_none(action: &SignalAction):<!wrt> int = "mac#anth_hold_none"
(* old is the_null_ptr: what was done before is not asked for. *)
fun os_sigaction(signal: SignalNumber, action: &SignalAction, old: ptr):<!wrt> int = "mac#sigaction"

(* ---- Waiting (poll.h) ---- *)

typedef AnyInt = [n:int] int(n)

macdef POLLIN = $extval(AnyInt, "POLLIN")
macdef POLLERR = $extval(uint, "POLLERR")
macdef POLLHUP = $extval(uint, "POLLHUP")
macdef POLLNVAL = $extval(uint, "POLLNVAL")

typedef PollFd = $extype_struct "struct pollfd" of {
    fd = AnyInt,
    events = AnyInt,
    revents = AnyInt
}

(* Sleeps until one of the n has something to tell, at most ms milliseconds (below 0: as long as it takes):
   how many have, below 0 when a signal or an error broke it off. One with a negative fd is not asked. *)
fun os_poll{n:nat}(fds: &(@[PollFd][n]) >> _, n: ulint(n), ms: int):<!wrt> int = "mac#poll"
