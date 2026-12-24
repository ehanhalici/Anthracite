(* Opening, reading, writing and ending a file through its handle, for the files_*.dats of this directory and
   instance_lock_win.dats. *)
staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os_win/handle.sats"
staload "os_win/wide.sats"
staload "os_win/files_time.sats"

(* Why a call failed, as far as anyone here asks (winerror.h). *)
datatype WinFault =
    (* nothing is at the path *)
    | FaultNothing
    (* Windows takes no such name, one too long among them: no file is there, and a directory asked for by it is not
       told as gone (files_dir_win.dats) *)
    | FaultNoName
    (* another program has the file open in a way that does not go with this: it may pass *)
    | FaultHeld
    (* the system refuses it: a right that is missing, a file that may only be read, or one that is held *)
    | FaultRefused
    (* the volume does not know the request *)
    | FaultUnknown
    | FaultOther

(* What GetLastError told. *)
fun win_fault(error: uint):<> WinFault

(* The text of path for a call: refused for one that names nothing on Windows (files_path.sats). A long one is
   told whole, in the form without a limit. *)
fun wide_path(path: string):<1> WideRead

(* How a file is opened, each word as CreateFileW takes it. *)
typedef OpenAs = @{
    access = uint,
    share = uint,
    how = uint,
    flags = uint
}

(* Others may read, write, rename and remove it meanwhile. *)
fun share_all():<> uint

datavtype Opening =
    | {l:addr} Opened of (Held(l) | ptr(l))
    | NotOpened of WinFault

(* A file another program holds is asked for again for up to PATIENCE_STEPS waits, each twice as long as the one
   before, a sixth of a second in all: a scanner or an indexer is through with a file by then. *)
macdef PATIENCE_STEPS = 4

fun open_wide(path: !Wide, way: OpenAs):<1> Opening
fun open_path(path: string, way: OpenAs):<1> Opening
(* Waits as the step of those before it asks; left counts down from PATIENCE_STEPS. *)
fun patience_wait(left: natLte(4)):<1> void

(* What one read of at most n bytes into b answers: the bytes read, 0 at the end of the file, ~1 when it
   failed. The _array forms are the same over bytes that are not a buffer's own. *)
fun handle_read{h:addr}{c:nat}{n:pos | n <= c}(
    pf: !Held(h) | handle: ptr(h),
    b: !BufN(c),
    n: int(n)
):<!wrt> [r:int | ~1 <= r; r <= n] int(r)
fun handle_read_array{h:addr}{l:addr}{c:nat}{n:pos | n <= c}(
    pf: !Held(h), at: !array_v(byte, l, c) | handle: ptr(h),
    bytes: ptr(l),
    n: int(n)
):<!wrt> [r:int | ~1 <= r; r <= n] int(r)
(* The first n bytes of b, all of them: a write that takes only a part goes on from there. *)
fun handle_write{h:addr}{c,n:nat | n <= c; n <= SZ_MAX}(
    pf: !Held(h) | handle: ptr(h),
    b: !BufN(c),
    n: int(n)
):<!wrt> Effected
fun handle_write_array{h:addr}{l:addr}{c,n:nat | n <= c; n <= SZ_MAX}(
    pf: !Held(h), at: !array_v(byte, l, c) | handle: ptr(h),
    bytes: ptr(l),
    n: int(n)
):<!wrt> Effected
(* The end of a file that was written, and how the writing went: done only when every byte was taken, the
   disk has them (FlushFileBuffers) and the close reported no error. The handle is closed in every case. *)
fun handle_finish{h:addr}(pf: Held(h) | handle: ptr(h), written: Effected):<!wrt> Effected
(* The end of a file that was only read: nothing can be lost by it. *)
fun handle_close{h:addr}(pf: Held(h) | handle: ptr(h)):<!wrt> void

(* ---- What is there ---- *)

datatype LinkRule =
    | LinkFollowed
    | LinkItself

(* What an open file is; with exists false everything else is 0, and fault is why it could not be asked. *)
typedef Found = @{
    exists = bool,
    fault = WinFault,
    directory = bool,
    (* a symbolic link or a junction: it stands for another place. The placeholders of a cloud folder and the like
       are reparse points too, but what they are is a file or a directory. *)
    link = bool,
    created = Ticks,
    written = Ticks,
    size = FileLength,
    device = ullint,
    inode = ullint
}

(* Whether the attributes and the tag of a reparse point are those of a link. *)
fun is_link_tag(attributes: uint, tag: uint):<> bool
fun found_of{h:addr}(pf: !Held(h) | handle: ptr(h)):<!wrt> Found
fun found_nothing(fault: WinFault):<> Found

(* What path names. *)
fun found_at(path: string, rule: LinkRule):<1> Found

(* ---- Removal ---- *)

datatype Removal =
    (* anything but a directory: a link to one is none *)
    | RemovalOfFile
    | RemovalOfDirectory

(* Removes what is open, when it is of that kind; a directory has to be empty. *)
fun handle_removed{h:addr}(pf: Held(h) | handle: ptr(h), kind: Removal):<!wrt> Effected
