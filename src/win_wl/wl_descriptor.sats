(* The descriptors of a Wayland window: its socket, the pipes of its selections, and the files that come and
   go with messages. Each is owned by its linear proof (os_posix/descriptor.sats): closed once, on every path.
   No call here waits. *)
staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "os_posix/descriptor.sats"
staload "win_wl/wl_wire.sats"

(* What a call that moves k bytes at most answers: how many it moved, or one of these. *)
typedef Moved(k:int) = [r:int | ~2 <= r; r <= k] int(r)

(* The other end is closed: nothing more comes. *)
macdef MOVED_END = 0
(* There is nothing to read, or no room to write, now. *)
macdef MOVED_LATER = arith_neg(1)
macdef MOVED_FAILED = arith_neg(2)

fun descriptor_close{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> void

(* Up to k bytes to the bytes of b from the one numbered s on. *)
fun descriptor_read{d:nat}{c:nat}{s:nat; k:pos | s + k <= c}(
    pf: !FdHeld(d) | fd: int(d),
    b: !BufN(c),
    s: int(s),
    k: int(k)
):<!wrt> Moved(k)
(* Up to k of the bytes of b from the one numbered s on go into a pipe. One that nobody reads any more is a
   failure, and is found before the write: writing there would raise SIGPIPE, which ends the program. *)
fun pipe_write{d:nat}{c:nat}{s:nat; k:pos | s + k <= c}(
    pf: !FdHeld(d) | fd: int(d),
    b: !BufN(c),
    s: int(s),
    k: int(k)
):<1> Moved(k)

datatype FileFate =
    | FileRead
    (* it is shorter than was said *)
    | FileShort
    | FileUnreadable

(* The first n bytes of a file, read and not mapped: one that is cut short does no harm. *)
fun descriptor_read_file{d:nat}{c,n:nat | n <= c; c <= SZ_MAX}(
    pf: !FdHeld(d) | fd: int(d),
    b: !BufN(c),
    n: int(n)
):<!wrt> FileFate

(* ---- Descriptors in a row ---- *)

(* What came and nothing took yet, or what waits to go out: the first one first. *)
datavtype DescriptorRow(int) =
    | DescriptorsNone(0) of ()
    | {n:nat}{d:nat} DescriptorsMore(n + 1) of (FdHeld(d) | int(d), DescriptorRow(n))

vtypedef Descriptors = [n:nat] DescriptorRow(n)

(* More of them than this wait for nobody: they came without the messages they belong to. *)
stadef DESCRIPTORS_MAX = 64

macdef DESCRIPTORS_MAX = 64

fun descriptors_free(row: Descriptors):<!wrt> void
(* One more, behind the others. *)
fun descriptors_add{d:nat}(pf: FdHeld(d) | row: &Descriptors >> _, fd: int(d)):<!wrt> void

datavtype DescriptorTaken =
    | TakenNone of ()
    | {d:nat} TakenOne of (FdHeld(d) | int(d))

fun descriptors_take(row: &Descriptors >> _):<!wrt> DescriptorTaken
fun descriptors_wait_here(row: !Descriptors):<> bool

(* ---- Pipes ---- *)

datavtype PipeOpening =
    | {r,w:nat} PipeOpen of (FdHeld(r), FdHeld(w) | int(r), int(w))
    | PipeNone of ()

(* The end to read does not wait; the end to write is for another program. *)
fun pipe_open():<!wrt> PipeOpening
(* A write into it does not wait from now on. *)
fun descriptor_unwaiting{d:nat}(pf: !FdHeld(d) | fd: int(d)):<!wrt> void

(* ---- The socket ---- *)

datatype SocketFault =
    (* the environment does not say where it is *)
    | SocketUnnamed
    | SocketPathTooLong
    (* the system has no socket to give *)
    | SocketNotMade
    (* nobody listens there *)
    | SocketNotConnected

datavtype SocketOpening =
    | {d:nat} SocketOpen of (FdHeld(d) | int(d))
    | SocketRefused of SocketFault

(* The socket at name in the directory, or at name when it is a path from the root on; empty is not named. *)
fun socket_open(directory: string, name: string):<!wrt> SocketOpening

(* Up to k bytes go to the bytes of the input from the one numbered s on; the descriptors that came with them
   go to the end of the row. Some that were lost on the way, or DESCRIPTORS_MAX of them that wait, are a
   failure. *)
fun socket_receive{d:nat}{s:nat; k:pos | s + k <= INPUT_BYTES}(
    pf: !FdHeld(d) | fd: int(d),
    input: !InputBytes,
    s: int(s),
    k: int(k),
    row: &Descriptors >> _
):<!wrt> Moved(k)
(* Up to k bytes of the output from the one numbered s on go out, and with the first of them the descriptors
   that wait: the peer has every one before the bytes that name it. *)
fun socket_send{d:nat}{s:nat; k:pos | s + k <= OUTPUT_BYTES}(
    pf: !FdHeld(d) | fd: int(d),
    output: !OutputBytes,
    s: int(s),
    k: int(k),
    row: &Descriptors >> _
):<!wrt> Moved(k)
