(* The connection of a Wayland window: the client's state (win_wl/wl_client.sats), the socket its bytes go
   through, and the pipes of its selections. This is the shell around that state: it reads, writes and waits,
   and decides nothing that is not about a descriptor.

   The connection is lost once, for one reason, which is logged; its socket is closed then, and the program
   is told to close its window (KindClose). *)
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "mem.sats"
staload "os/wake.sats"
staload "os_posix/descriptor.sats"
staload "win/input.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_descriptor.sats"
staload "win_wl/wl_transfer.sats"

datavtype Connection =
    | {d:nat} ConnectionOpen of (FdHeld(d) | int(d))
    | ConnectionClosed of ()

(* The pipes other programs asked the contents of the selection into, and the form they asked for, in the
   order the program is told of them. *)
datavtype AskedRow(int) =
    | AskedNone(0) of ()
    | {n:nat}{d:nat} AskedMore(n + 1) of (FdHeld(d) | int(d), SelectionForm, AskedRow(n))

vtypedef Asked = [n:nat] AskedRow(n)

(* How many can wait for the program. *)
stadef ASKED_MAX = 16

macdef ASKED_MAX = 16

vtypedef LinkState = @{
    client = Client,
    connection = Connection,
    (* the compositor does not take what is sent any more: what it said last can still be read *)
    unsendable = bool,
    (* the descriptors that came and nothing took yet, and those that wait to go out *)
    came = Descriptors,
    leaving = Descriptors,
    asked = Asked,
    giving = [n:nat | n <= GIVING_MAX] Giving(n),
    taking = Taking,
    (* what was pasted last, until the program reads it *)
    pasted = Pasted,
    undecorated_told = bool
}

datavtype WinLink =
    WIN_LINK of LinkState

(* The moment it is. *)
fun instant_now():<!ref> Instant

(* ---- Opening ---- *)

datavtype LinkOpening =
    (* the window is there, and has a size *)
    | LinkReady of WinLink
    (* the reason is logged *)
    | LinkRefused of ()

fun link_open():<1> LinkOpening
fun link_close(link: WinLink):<1> void

(* ---- The running window ---- *)

(* Everything goes on as far as it can without waiting. *)
fun link_go(r: &LinkState >> _):<1> void
(* What is written goes out as far as the socket takes it. *)
fun link_flush(r: &LinkState >> _):<!wrt> void
(* Sleeps until the connection or a pipe has something to go on with, wake has news, a held key types, a frame
   there was no memory for is to be tried again, or ms milliseconds are over: the answer is that of
   descriptors_listen (os_posix/wait.sats). *)
fun link_listen{ms:int}(
    r: &LinkState >> _,
    wake: &Wake >> _,
    ms: int(ms)
):<1> [k:int | k >= ~1] int(k)

datatype LinkGoal =
    (* the compositor did everything that was asked *)
    | GoalSynced
    (* the window has its first size *)
    | GoalConfigured
    (* the buffers of the graphics card it can take are told *)
    | GoalCard

(* Waits for the compositor to come so far, a few seconds at most; false when it did not. *)
fun link_reach(r: &LinkState >> _, goal: LinkGoal):<1> bool

(* ---- Selections ---- *)

datavtype PipeAsked =
    | {d:nat} PipeAsked of (FdHeld(d) | int(d), SelectionForm)
    | PipeNotAsked of ()

(* The pipe of the KindSelReq that was taken last. *)
fun link_pipe_asked(r: &LinkState >> _):<!wrt> PipeAsked
(* What was pasted is there: the program is told of it. *)
fun link_pasted_here(r: &LinkState >> _, pasted: Pasted):<1> void
