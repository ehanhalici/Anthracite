%{#
#include <errno.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/uio.h>
#include <sys/un.h>
#include <unistd.h>
%}

(* The calls the connection to a Wayland compositor and the pipes of its selections are made of, as they
   answer: win_wl/wl_descriptor.dats alone imports this face and reads each answer once. POSIX and nothing
   else (tools/lint/os_calls.toml). *)
staload "os_posix/descriptor.sats"

typedef AnyInt = [n:int] int(n)

(* Why the last call failed: read right after it, once, and only when it did. *)
macdef errno_now = $extval(int, "errno")
macdef EINTR = $extval(int, "EINTR")
macdef EAGAIN = $extval(int, "EAGAIN")
macdef EWOULDBLOCK = $extval(int, "EWOULDBLOCK")

(* ---- Descriptors ---- *)

(* A place for a descriptor a call hands over: ~1 is none. One that is there is owned by whoever takes it
   out, so the scope of such a place does not close over it. *)
vtypedef FdSlot = [d:int | d >= ~1] (option_v(FdHeld(d), d >= 0) | int(d))
typedef NoFd = int(~1)

(* The descriptor is gone whatever the answer. *)
fun os_close{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> int = "mac#close"

macdef F_SETFD = $extval(int, "F_SETFD")
macdef FD_CLOEXEC = $extval(uint, "FD_CLOEXEC")
macdef F_GETFL = $extval(int, "F_GETFL")
macdef F_SETFL = $extval(int, "F_SETFL")
macdef O_NONBLOCK = $extval(uint, "O_NONBLOCK")

fun os_descriptor_setting{d:nat}(
    pf: !FdHeld(d) | fd: int(d),
    command: int,
    setting: uint
):<!wrt> int = "mac#fcntl"

(* The bytes moved, at most n; below 0 when the call failed. *)
fun os_read{d:nat}(pf: !FdHeld(d) | fd: int(d), bytes: ptr, n: size_t):<!wrt> ssize_t = "mac#read"
fun os_write{d:nat}(pf: !FdHeld(d) | fd: int(d), bytes: ptr, n: size_t):<!wrt> ssize_t = "mac#write"
(* From the byte numbered at on, wherever the descriptor stands. *)
fun os_read_at{d:nat}(
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    n: size_t,
    at: lint
):<!wrt> ssize_t = "mac#pread"

(* 0 when it made one: the end to read is the first, the end to write the second. A call that failed wrote
   neither. *)
fun os_pipe(ends: &(@[NoFd][2]) >> @[FdSlot][2]):<!wrt> int = "mac#pipe"

(* ---- The socket ---- *)

macdef AF_UNIX = $extval(int, "AF_UNIX")
macdef SOCK_STREAM = $extval(int, "SOCK_STREAM")

fun os_socket(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | domain: int,
    kind: int,
    protocol: int
):<!wrt> #[d:int] int(d) = "mac#socket"

(* The path of a socket: Linux has room for 108 bytes, the BSDs and macOS for 104, the NUL among them. *)
stadef SOCKET_PATH_BYTES = 104

macdef SOCKET_PATH_BYTES = 104

typedef SocketAddress = $extype_struct "struct sockaddr_un" of {
    sun_family = uint,
    sun_path = @[char][SOCKET_PATH_BYTES]
}

(* C asks for the address of any kind of socket, by the pointer. *)
fun os_connect{d:nat}{l:addr}(
    pf: !FdHeld(d), at: !SocketAddress @ l | fd: int(d),
    address: ptr(l),
    n: uint
):<!wrt> int = "mac#connect"

(* ---- Messages, and the descriptors that travel with them ---- *)

typedef IoPiece = $extype_struct "struct iovec" of {
    iov_base = ptr,
    iov_len = size_t
}

(* The bytes are in the piece at p; what travels beside them has k bytes at c. *)
typedef MessageHeader(p:addr,c:addr) = $extype_struct "struct msghdr" of {
    msg_name = ptr(null),
    msg_namelen = uint,
    msg_iov = ptr(p),
    msg_iovlen = size_t(1),
    msg_control = ptr(c),
    msg_controllen = size_t,
    msg_flags = AnyInt
}

(* POSIX.1-2008 has no macro for the length of what travels beside the bytes: wl_descriptor.dats counts it
   from the structs below. *)
typedef ControlHeader = $extype_struct "struct cmsghdr" of {
    cmsg_len = size_t,
    cmsg_level = AnyInt,
    cmsg_type = AnyInt
}

macdef SOL_SOCKET = $extval(int, "SOL_SOCKET")
macdef SCM_RIGHTS = $extval(int, "SCM_RIGHTS")
(* A peer that is gone answers an error, not SIGPIPE. *)
macdef MSG_NOSIGNAL = $extval(int, "MSG_NOSIGNAL")
(* There was more beside the bytes than there was room for. *)
macdef MSG_CTRUNC = $extval(uint, "MSG_CTRUNC")

(* The most descriptors one message carries: what every Wayland library sends and has room for. *)
stadef RIGHTS_MAX = 28

macdef RIGHTS_MAX = 28

(* Room for them, with the header; before the call every place is ~1, and it writes the first ones. *)
typedef RightsRoom = $extype_struct "struct { struct cmsghdr head; int fds[28]; }" of {
    head = ControlHeader,
    fds = @[NoFd][RIGHTS_MAX]
}

vtypedef RightsTaken = $extype_struct "struct { struct cmsghdr head; int fds[28]; }" of {
    head = ControlHeader,
    fds = @[FdSlot][RIGHTS_MAX]
}

(* Descriptors that are lent: the kernel gives the peer its own. *)
typedef RightsLent = $extype_struct "struct { struct cmsghdr head; int fds[28]; }" of {
    head = ControlHeader,
    fds = @[FdRead][RIGHTS_MAX]
}

(* The bytes taken, below 0 when there are none. *)
fun os_recvmsg{d:nat}{p,c:addr}(
    pf: !FdHeld(d), piece: !IoPiece @ p, rights: !RightsRoom @ c >> RightsTaken @ c | fd: int(d),
    header: &MessageHeader(p, c) >> _,
    flags: int
):<!wrt> ssize_t = "mac#recvmsg"
(* The bytes that went out, below 0 when none did; descriptors go with the first of them. *)
fun os_sendmsg{d:nat}{p,c:addr}(
    pf: !FdHeld(d), piece: !IoPiece @ p, rights: !RightsLent @ c | fd: int(d),
    header: &MessageHeader(p, c),
    flags: int
):<!wrt> ssize_t = "mac#sendmsg"
