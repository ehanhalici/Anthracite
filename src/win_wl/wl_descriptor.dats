(* The descriptors of a Wayland window (win_wl/wl_descriptor.sats), over the calls of POSIX. Each answer is
   read once, where it is answered. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "mem.sats"
staload "os/wake.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/wait.sats"
staload "win_wl/socket_c.sats"
staload "win_wl/wl_descriptor.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/checked_ix.hats"

(* The signals in a row after which a call is given up: none of them let it move a byte. *)
#define INTERRUPTIONS_MAX 4096

(* ---- Calls that move bytes ---- *)

datatype CallFault =
    (* a signal cut it short: it is asked again *)
    | CallInterrupted
    | CallLater
    | CallFailed

fn call_fault():<!wrt> CallFault = let
    val e = int_word(errno_now)
in
    if e = int_word(EINTR) then
        CallInterrupted()
    else if e = int_word(EAGAIN) then
        CallLater()
    else if e = int_word(EWOULDBLOCK) then
        CallLater()
    else
        CallFailed()
end

(* What a call of at most k bytes answers, as an int. *)
fn moved(answer: ssize_t):<> [r:int] int(r) = int_word(g0int2int_ssize_int(answer))

datatype Asking =
    | AskRead
    | AskWrite

fn move_asked{d:nat}{k:pos}(
    pf: !FdHeld(d) | fd: int(d),
    asking: Asking,
    bytes: ptr,
    k: int(k)
):<!wrt> ssize_t =
    case+ asking of
    | AskRead() => os_read(pf | fd, bytes, i2sz(k))
    | AskWrite() => os_write(pf | fd, bytes, i2sz(k))

(* The k bytes are at bytes: the faces below hold the proof of it. *)
fun move_bytes{d:nat}{k:pos}{b:nat} .<b>. (
    pf: !FdHeld(d) | fd: int(d),
    asking: Asking,
    bytes: ptr,
    k: int(k),
    left: Budget(b)
):<!wrt> Moved(k) = let
    val got = moved(move_asked(pf | fd, asking, bytes, k))
in
    if got > k then
        MOVED_FAILED
    else if got >= 0 then
        got
    else
        case+ call_fault() of
        | CallLater() => MOVED_LATER
        | CallFailed() => MOVED_FAILED
        | CallInterrupted() =>
            if budget_left(left) > 0 then
                move_bytes(pf | fd, asking, bytes, k, budget_spend(left))
            else
                MOVED_FAILED
end

implement descriptor_read(pf | fd, b, s, k) =
    move_bytes(pf | fd, AskRead(), ptr_add<byte>(bufn_ptr(b), s), k, budget_make(INTERRUPTIONS_MAX))

(* What there is to know of the pipe right now. *)
fn pipe_news{d:nat}(pf: !FdHeld(d) | fd: int(d)):<1> News = let
    var one = @[Listened][1] (listened(fd, ListenWrite()))
    var wake: Wake = ~1
    (* no action: the place tells, and nothing is waited for *)
    val _ = descriptors_listen(one, 1, wake, 0)
    val told = one.[0]
in
    told.news
end

(* A pipe that takes no byte has no room: 0 is no end here. *)
implement pipe_write(pf | fd, b, s, k) =
    case+ pipe_news(pf | fd) of
    | NewsNone() => MOVED_LATER
    | NewsEnded() => MOVED_FAILED
    | NewsReady() => let
            val at = ptr_add<byte>(bufn_ptr(b), s)
            val put = move_bytes(pf | fd, AskWrite(), at, k, budget_make(INTERRUPTIONS_MAX))
        in
            if put = 0 then MOVED_LATER else put
        end

(* The bytes of the file from the one numbered o on. *)
fun file_rest{d:nat}{c,n:nat | n <= c; c <= SZ_MAX}{o:nat | o <= n}{b:nat} .<n-o,b>. (
    pf: !FdHeld(d) | fd: int(d),
    dst: !BufN(c),
    o: int(o),
    n: int(n),
    left: Budget(b)
):<!wrt> FileFate =
    if o >= n then
        FileRead()
    else let
        val rest = n - o
        val at = ptr_add<byte>(bufn_ptr(dst), o)
        val got = moved(os_read_at(pf | fd, at, i2sz(rest), anth_i2lint(o)))
    in
        if got > rest then
            FileUnreadable()
        else if got > 0 then
            file_rest(pf | fd, dst, o + got, n, budget_make(INTERRUPTIONS_MAX))
        else if got = 0 then
            FileShort()
        else
            case+ call_fault() of
            | CallLater() => FileUnreadable()
            | CallFailed() => FileUnreadable()
            | CallInterrupted() =>
                if budget_left(left) > 0 then
                    file_rest(pf | fd, dst, o, n, budget_spend(left))
                else
                    FileUnreadable()
    end

implement descriptor_read_file(pf | fd, b, n) =
    file_rest(pf | fd, b, 0, n, budget_make(INTERRUPTIONS_MAX))

(* ---- What a descriptor is like ---- *)

(* A program this one starts does not get it. *)
fn kept_from_others{d:nat}(pf: !FdHeld(d) | fd: int(d)):<!wrt> void = let
    (* no error: the descriptor is open *)
    val _ = os_descriptor_setting(pf | fd, F_SETFD, FD_CLOEXEC)
in
end

implement descriptor_unwaiting(pf | fd) = let
    val flags = int_word(os_descriptor_setting(pf | fd, F_GETFL, 0u))
in
    if flags >= 0 then let
        (* no error: the flags are its own, and one more a pipe and a socket have *)
        val _ = os_descriptor_setting(pf | fd, F_SETFL, u_of(flags) lor O_NONBLOCK)
    in
    end else
        ()
end

(* no action: the descriptor is gone either way *)
implement descriptor_close(pf | fd) = seen_int(int_word(os_close(pf | fd)))

(* ---- Descriptors in a row ---- *)

fun row_free{n:nat} .<n>. (row: DescriptorRow(n)):<!wrt> void =
    case+ row of
    | ~DescriptorsNone() => ()
    | ~DescriptorsMore(pf | fd, rest) => let
            val () = descriptor_close(pf | fd)
        in
            row_free(rest)
        end

implement descriptors_free(row) = row_free(row)

implement descriptors_wait_here(row) =
    case+ row of
    | DescriptorsNone() => false
    | DescriptorsMore(_ | _, _) => true

(* More than k of them wait. *)
fun row_exceeds{n,k:nat} .<n>. (row: !DescriptorRow(n), k: int(k)):<> bool =
    case+ row of
    | DescriptorsNone() => false
    | DescriptorsMore(_ | _, rest) => if k = 0 then true else row_exceeds(rest, k - 1)

fun row_extended{n,d:nat} .<n>. (
    pf: FdHeld(d) | row: &DescriptorRow(n) >> DescriptorRow(n + 1),
    fd: int(d)
):<!wrt> void =
    case+ row of
    | ~DescriptorsNone() => row := DescriptorsMore(pf | fd, DescriptorsNone())
    | @DescriptorsMore(_ | _, rest) => let
            val () = row_extended(pf | rest, fd)
        in
            fold@(row)
        end

implement descriptors_add(pf | row, fd) = row_extended(pf | row, fd)

implement descriptors_take(row) =
    case+ row of
    | DescriptorsNone() => TakenNone()
    | ~DescriptorsMore(pf | fd, rest) => let
            val () = row := rest
        in
            TakenOne(pf | fd)
        end

(* ---- Places a call hands descriptors over in ---- *)

(* The descriptor of the place goes to the row; the place is empty again. *)
fn slot_taken{l:addr}(
    slot: !FdSlot @ l >> NoFd @ l | at: ptr(l),
    row: &Descriptors >> _
):<!wrt> void = let
    val (pf | fd) = !at
    val () = !at := ~1
in
    if fd >= 0 then let
        prval Some_v(held) = pf
        val () = kept_from_others(held | fd)
    in
        descriptors_add(held | row, fd)
    end else let
        prval None_v() = pf
    in
    end
end

(* Those before are empty (done), the rest is not looked at yet. *)
fun slots_taken{l:addr}{n,i:nat | i <= n; n <= RIGHTS_MAX} .<n-i>. (
    done: array_v(NoFd, l, i), rest: array_v(FdSlot, l + i * sizeof(FdSlot), n - i) | at: ptr(l
        + i * sizeof(FdSlot)),
    i: int(i),
    n: int(n),
    row: &Descriptors >> _
):<!wrt>(array_v(NoFd, l, n) | void) =
    if i < n then let
        prval @(slot, rest) = array_v_uncons(rest)
        val () = slot_taken(slot | at, row)
    in
        slots_taken(array_v_extend(done, slot), rest | ptr_succ<FdSlot>(at), i + 1, n, row)
    end else let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end

fn all_taken{l:addr}{n:nat | n <= RIGHTS_MAX}(
    slots: array_v(FdSlot, l, n) | at: ptr(l),
    n: int(n),
    row: &Descriptors >> _
):<!wrt>(array_v(NoFd, l, n) | void) = slots_taken{l}{n,0}(array_v_nil(), slots | at, 0, n, row)

(* ---- Pipes ---- *)

(* What a call handed over in the row is a pipe when it is two descriptors. *)
fn pipe_of(row: Descriptors):<!wrt> PipeOpening =
    case+ row of
    | ~DescriptorsMore(from_there | read_end, rest) => (
            case+ rest of
            | ~DescriptorsMore(to_there | write_end, others) => let
                    val () = descriptors_free(others)
                    val () = descriptor_unwaiting(from_there | read_end)
                in
                    PipeOpen(from_there, to_there | read_end, write_end)
                end
            | ~DescriptorsNone() => let
                    val () = descriptor_close(from_there | read_end)
                in
                    PipeNone()
                end
        )
    | ~DescriptorsNone() => PipeNone()

implement pipe_open() = let
    var ends = @[NoFd][2] (~1)
    (* no action: a call that failed wrote no descriptor, and the places tell *)
    val _ = os_pipe(ends)
    var row: Descriptors = DescriptorsNone()
    val (pf | ()) = all_taken(view@(ends) | addr@(ends), 2, row)
    prval () = view@(ends) := pf
in
    pipe_of(row)
end

(* ---- The path of the socket ---- *)

typedef SocketPath = @[char][SOCKET_PATH_BYTES]

stadef PATH_ROOM = SOCKET_PATH_BYTES

(* The text goes to the path from place i on, its NUL left out: the place after it, below 0 when it does not
   fit with one. *)
fun path_put{n,k,i:nat | k <= n; k <= i; i < PATH_ROOM} .<n-k>. (
    path: &SocketPath >> _,
    i: int(i),
    s: string(n),
    k: int(k)
):<!wrt> [r:int | ~1 <= r; r < PATH_ROOM] int(r) =
    if string_is_atend(s, k) then
        i
    else if i + 1 < SOCKET_PATH_BYTES then let
        val () = path.[i] := string_get_at_gint(s, k)
    in
        path_put(path, i + 1, s, k + 1)
    end else
        ~1

fn is_from_root(name: string):<> bool = let
    val s = airlock_string(name)
in
    if string_is_atend(s, 0) then
        false
    else
        string_get_at_gint(s, 0) = '/'
end

fn is_empty(s: string):<> bool = string_is_atend(airlock_string(s), 0)

datatype PathFate =
    | PathThere
    | PathUnnamed
    | PathTooLong

fn path_made(path: &SocketPath >> _, directory: string, name: string):<!wrt> PathFate =
    if is_empty(name) then
        PathUnnamed()
    else if is_from_root(name) then (
        if path_put(path, 0, airlock_string(name), 0) >= 0 then
            PathThere()
        else
            PathTooLong()
    ) else if is_empty(directory) then
        PathUnnamed()
    else let
        val i = path_put(path, 0, airlock_string(directory), 0)
    in
        if i < 0 then
            PathTooLong()
        else let
            val i = path_put(path, i, "/", 0)
        in
            if i < 0 then
                PathTooLong()
            else if path_put(path, i, airlock_string(name), 0) >= 0 then
                PathThere()
            else
                PathTooLong()
        end
    end

(* ---- The socket ---- *)

fn socket_connected{d:nat}(
    pf: FdHeld(d) | fd: int(d),
    address: &SocketAddress
):<!wrt> SocketOpening = let
    val () = kept_from_others(pf | fd)
    val size = g0uint2uint_size_uint(sizeof<SocketAddress>)
    val status = int_word(os_connect(pf, view@(address) | fd, addr@(address), size))
in
    if status = 0 then let
        val () = descriptor_unwaiting(pf | fd)
    in
        SocketOpen(pf | fd)
    end else let
        val () = descriptor_close(pf | fd)
    in
        SocketRefused(SocketNotConnected())
    end
end

fn socket_made(address: &SocketAddress):<!wrt> SocketOpening = let
    prval pf = unit_v()
    val fd = os_socket(pf | AF_UNIX, SOCK_STREAM, 0)
in
    if fd >= 0 then let
        prval Some_v(held) = pf
    in
        socket_connected(held | fd, address)
    end else let
        prval None_v() = pf
    in
        SocketRefused(SocketNotMade())
    end
end

implement socket_open(directory, name) = let
    var address: SocketAddress
    val () = address.sun_family := g0int2uint_int_uint(AF_UNIX)
    val () = array_initize_elt<char>(address.sun_path, i2sz(SOCKET_PATH_BYTES), '\000')
in
    case+ path_made(address.sun_path, directory, name) of
    | PathThere() => socket_made(address)
    | PathUnnamed() => SocketRefused(SocketUnnamed())
    | PathTooLong() => SocketRefused(SocketPathTooLong())
end

(* ---- Messages ---- *)

(* What a message of k bytes at bytes brings; the descriptors that travel beside them go to the row. *)
fn receive_once{d:nat}{k:pos}(
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    k: int(k),
    row: &Descriptors >> _,
    whole: &bool? >> bool
):<!wrt> [r:int] int(r) = let
    var piece: IoPiece
    val () = piece.iov_base := bytes
    val () = piece.iov_len := i2sz(k)
    var rights: RightsRoom
    val () = rights.head.cmsg_len := i2sz(0)
    val () = rights.head.cmsg_level := 0
    val () = rights.head.cmsg_type := 0
    val () = array_initize_elt<NoFd>(rights.fds, i2sz(RIGHTS_MAX), ~1)
    var header: MessageHeader(piece, rights)
    val () = header.msg_name := the_null_ptr
    val () = header.msg_namelen := 0u
    val () = header.msg_iov := addr@(piece)
    val () = header.msg_iovlen := i2sz(1)
    val () = header.msg_control := addr@(rights)
    val () = header.msg_controllen := sizeof<RightsRoom>
    val () = header.msg_flags := 0
    val got = os_recvmsg(pf, view@(piece), view@(rights) | fd, header, 0)
    prval taken = view@(rights.fds)
    val (taken | ()) = all_taken(taken | addr@(rights.fds), RIGHTS_MAX, row)
    prval () = view@(rights.fds) := taken
    val cut = g0int2uint_int_uint(header.msg_flags) land MSG_CTRUNC
    val () = whole := (cut = 0u)
in
    moved(got)
end

fun receive_asked{d:nat}{k:pos}{b:nat} .<b>. (
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    k: int(k),
    row: &Descriptors >> _,
    left: Budget(b)
):<!wrt> Moved(k) = let
    var whole: bool
    val got = receive_once(pf | fd, bytes, k, row, whole)
in
    if got > k then
        MOVED_FAILED
    else if got >= 0 then (
        if ~whole then
            MOVED_FAILED
        else if row_exceeds(row, DESCRIPTORS_MAX) then
            MOVED_FAILED
        else
            got
    ) else
        case+ call_fault() of
        | CallLater() => MOVED_LATER
        | CallFailed() => MOVED_FAILED
        | CallInterrupted() =>
            if budget_left(left) > 0 then
                receive_asked(pf | fd, bytes, k, row, budget_spend(left))
            else
                MOVED_FAILED
end

implement socket_receive(pf | fd, input, s, k, row) =
    receive_asked(
        pf | fd,
        ptr_add<byte>(bufn_ptr(input), s),
        k,
        row,
        budget_make(INTERRUPTIONS_MAX)
    )

(* The first descriptors of the row are lent to the places from i on: how many places have one. *)
fun rights_lent{n,i:nat | i <= RIGHTS_MAX} .<n>. (
    row: !DescriptorRow(n),
    fds: &(@[FdRead][RIGHTS_MAX]) >> _,
    i: int(i)
):<!wrt> natLte(RIGHTS_MAX) =
    case+ row of
    | DescriptorsNone() => i
    | DescriptorsMore(_ | fd, rest) =>
        if i < RIGHTS_MAX then let
            val () = fds.[i] := fd
        in
            rights_lent(rest, fds, i + 1)
        end else
            i

(* The first n went out: the peer has its own of them. *)
fun rights_gone{n:nat} .<n>. (row: &Descriptors >> _, n: int(n)):<!wrt> void =
    if n > 0 then
        case+ descriptors_take(row) of
        | ~TakenNone() => ()
        | ~TakenOne(pf | fd) => let
                val () = descriptor_close(pf | fd)
            in
                rights_gone(row, n - 1)
            end
    else
        ()

(* With the first bytes go as many descriptors as one message has room for; when more wait, a single byte
   goes with these, and the others go with the next. *)
fn send_once{d:nat}{k:pos}(
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    k: int(k),
    row: &Descriptors >> _
):<!wrt> [r:int] int(r) = let
    var rights: RightsLent
    val () = array_initize_elt<FdRead>(rights.fds, i2sz(RIGHTS_MAX), ~1)
    val n = rights_lent(row, rights.fds, 0)
    val beside = sizeof<ControlHeader> +i2sz(4 * n)
    val () = rights.head.cmsg_len := beside
    val () = rights.head.cmsg_level := int_word(SOL_SOCKET)
    val () = rights.head.cmsg_type := int_word(SCM_RIGHTS)
    var piece: IoPiece
    val () = piece.iov_base := bytes
    val bytes_now = (
        if row_exceeds(row, RIGHTS_MAX) then
            i2sz(1)
        else
            i2sz(k)
    ): size_t
    val () = piece.iov_len := bytes_now
    var header: MessageHeader(piece, rights)
    val () = header.msg_name := the_null_ptr
    val () = header.msg_namelen := 0u
    val () = header.msg_iov := addr@(piece)
    val () = header.msg_iovlen := i2sz(1)
    val () = header.msg_control := addr@(rights)
    val beside_now = (if n > 0 then beside else i2sz(0)): size_t
    val () = header.msg_controllen := beside_now
    val () = header.msg_flags := 0
    val put = moved(os_sendmsg(pf, view@(piece), view@(rights) | fd, header, MSG_NOSIGNAL))
    val () = if put > 0 then rights_gone(row, n) else ()
in
    put
end

fun send_asked{d:nat}{k:pos}{b:nat} .<b>. (
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    k: int(k),
    row: &Descriptors >> _,
    left: Budget(b)
):<!wrt> Moved(k) = let
    val put = send_once(pf | fd, bytes, k, row)
in
    if put > k then
        MOVED_FAILED
    else if put > 0 then
        put
    else if put = 0 then
        MOVED_LATER
    else
        case+ call_fault() of
        | CallLater() => MOVED_LATER
        | CallFailed() => MOVED_FAILED
        | CallInterrupted() =>
            if budget_left(left) > 0 then
                send_asked(pf | fd, bytes, k, row, budget_spend(left))
            else
                MOVED_FAILED
end

implement socket_send(pf | fd, output, s, k, row) =
    send_asked(pf | fd, ptr_add<byte>(bufn_ptr(output), s), k, row, budget_make(INTERRUPTIONS_MAX))
