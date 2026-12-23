staload "mem.sats"
staload "effect/need.sats"

(* The one parse of what the system answers. The bindings of os/fs.sats return the bare int of a C
   call; each function here makes that call, reads its int once and hands on a typed value: an
   answer to a question is a bool, an effect says how it ended (Effected), a count or a descriptor
   carries its range. A buffer C fills is passed with its capacity as a static fact, so C is never
   told of more room than there is. *)

(* The one log line of a broken C answer (here and in core_platform/platform.dats): the value v that
   site read outside its range lo .. hi. *)
fun int_range_rejected{lo,hi:int}{v:int | v < lo || v > hi}(site: string, v: int(v)):<1> void

(* ---- Descriptors ---------------------------------------------------------------- *)

(* What a call that opens something answers: a descriptor, or ~1 when it could not. *)
typedef FdRead = [d:int | d >= ~1] int(d)
(* An open descriptor. *)
typedef Fd = [d:nat] int(d)

fun fs_open_file(path: string):<!wrt> FdRead
(* The bytes read into b (0 at end of file), or ~1 when n is 0 or the read fails. *)
fun fs_read_buf{c,n:nat | n <= c}(
    fd: Fd,
    b: !BufN(c),
    n: int(n)
):<1> [r:int | ~1 <= r; r <= n] int(r)

(* ---- Questions ------------------------------------------------------------------ *)

fun path_exists(path: string):<!ntm,!ref,!wrt> bool
fun path_is_dir(path: string):<!ntm,!ref,!wrt> bool
(* Whether path itself is a symbolic link (the link is not followed). *)
fun path_is_link(path: string):<1> bool
(* The size of the file at path, or ~1 when it cannot be stated (nothing there, or above 2 GiB). *)
fun file_size(path: string):<!ntm,!ref,!wrt> [r:int | r >= ~1] int(r)

(* ---- Effects -------------------------------------------------------------------- *)

(* 1 when the n bytes reached path atomically, else 0. *)
fun fs_write_buf(path: string, b: !Buf, n: Nat):<1> [r:nat | r <= 1] int(r)
(* The whole length of b becomes the file at path, atomically. *)
fun write_file(path: string, b: !Buf):<1> Effected
fun create_empty_file(path: string):<1> Effected
fun make_dir(path: string):<!wrt> Effected
fun rename_path(src: string, dst: string):<!wrt> Effected
(* The files at a and b change places in one step: neither path is ever without a file. It fails when
   one of them is not there and on a file system that cannot. *)
fun swap_paths(a: string, b: string):<!wrt> Effected
(* The file at src goes to dst, where nothing may be. *)
fun rename_new(src: string, dst: string):<!wrt> Effected
fun unlink_file(path: string):<!wrt> Effected
fun remove_dir(path: string):<!wrt> Effected
fun copy_file(src: string, dst: string):<!ntm,!ref,!wrt> Effected
(* A new directory of its own for a self test; its path is a C string in dst (empty on failure). *)
fun make_temp_dir(dst: !Buf):<!wrt> Effected

(* ---- File times ------------------------------------------------------------------ *)

(* The creation time the file system records: false when it has none (nothing is written). *)
fun birth_time(path: string, seconds: &lint >> _, nanoseconds: &SubSecond >> _):<1> bool

(* The creation time kept in the file's extended attribute. Only BirthKept writes a time. *)
datatype BirthKeeping =
    | BirthKept
    | BirthNotKept
    | BirthNoTimeRecord

fun kept_birth_time(
    path: string,
    seconds: &lint >> _,
    nanoseconds: &SubSecond >> _
):<1> BirthKeeping
(* The nanoseconds are below a second, as the reader of the record asks: what is kept here is
   read back. *)
fun keep_birth_time(path: string, seconds: lint, nanoseconds: SubSecond):<!wrt> Effected

(* ---- Directories ----------------------------------------------------------------- *)

(* What opening a directory gave: its handle (l), no directory at the path, or why the one there
   could not be opened: it is never read as absent. Linear, as DirNext is: only a failure holds a
   cell. *)
datavtype DirOpening(addr) =
    | {l:agz} DirIsOpen(l) of ()
    | DirIsAbsent(null) of ()
    | DirNotOpened(null) of IngressError

fun open_dir(path: string, d: &ptr? >> ptr(l)):<1> #[l:agez] DirOpening(l)

(* An entry of the open directory dir by its name; the_null_ptr for dir: name is a path of its own.
   What dir was opened as stays the one meant, whatever its path names by now, and an entry that is a
   symbolic link is itself meant, never what it names: it is not opened, and no directory. *)
fun open_dir_in(dir: ptr, name: string, d: &ptr? >> ptr(l)):<1> #[l:agez] DirOpening(l)
fun unlink_in(dir: ptr, name: string):<!wrt> Effected
fun remove_dir_in(dir: ptr, name: string):<!wrt> Effected

(* The next entry of an open directory: its kind, the end, or why the listing broke off (entries may
   then be missing: it is never read as the end). DirNextUnknown is an entry whose kind the file
   system does not report. Only a failure holds a cell, freed by the match, as EffectFailed's is; the
   value is linear, so a caller cannot drop a failure unseen. *)
datavtype DirNext =
    | DirNextEnd of ()
    | DirNextFile of ()
    | DirNextSub of ()
    | DirNextUnknown of ()
    | DirNextFailed of IngressError

(* The room an entry's name takes: at most NAME_MAX (255) bytes and the NUL. *)
macdef DIR_NAME_BYTES = 256

(* The walks that look below a directory (the watcher, the link search) read at most this many
   entries of one directory; a longer listing is told as cut. *)
stadef DIR_ENTRIES_MAX = 1000000

macdef DIR_ENTRIES_MAX = 1000000

(* The entry's name goes to name as a C string. The room c holds the longest name by its type, so
   a name is never cut: a cut one would name another entry. *)
fun dir_next_entry{c:nat | c >= 256}(d: ptr, name: !BufN(c), c: int(c)):<1> DirNext

(* ---- The unsaved copies ----------------------------------------------------------- *)

(* The path of the unsaved copy of the note at path as a C string (the length stays 0; empty for
   an empty path). The first makes the folder of the copies when it is not there. *)
fun vfs_path_of(path: string):<1> Buf
fun vfs_name_of(path: string):<1> Buf

(* ---- Change notifications (inotify) ------------------------------------------------ *)

(* A descriptor whose reads do not wait. *)
fun inotify_open():<!wrt> FdRead
(* The watch of the directory at path, or ~1. *)
fun inotify_watch(fd: Fd, path: string, mask: uint):<!wrt> [r:int | r >= ~1] int(r)
fun inotify_unwatch(fd: Fd, wd: Fd):<!wrt> Effected
(* The bytes of the records waiting, or ~1 (none waits, or the read failed). *)
fun inotify_read{c,n:nat | n <= c}(
    fd: Fd,
    b: !BufN(c),
    n: int(n)
):<!wrt> [r:int | ~1 <= r; r <= n] int(r)

(* ---- The process ------------------------------------------------------------------- *)

(* The lock file at path: held (its descriptor), ~1 when another process holds it (owner is then
   the pid the file names, 0 for none), ~2 when it cannot be opened. *)
fun instance_lock(path: string, owner: &Nat >> _):<!wrt> [r:int | r >= ~2] int(r)
(* 0, or ~1 when the wait was cut short. *)
fun pause_microseconds(us: Nat):<!wrt> [r:int | ~1 <= r; r <= 0] int(r)
(* The resident memory in KiB (0 when the system does not report it), ~1 for a negative report. *)
fun resident_kb():<!ref> [r:int | r >= ~1] int(r)
fun argument_count():<!ref> Nat
(* The working directory, or a font file path, as a C string in dst: whether there is one. *)
fun c_cwd_buf{c,n:nat | n <= c}(dst: !BufN(c), n: int(n)):<1> bool
fun c_fc_font_buf{c,n:nat | n <= c}(dst: !BufN(c), n: int(n)):<1> bool
fun c_fc_arabic_font_buf{c,n:nat | n <= c}(dst: !BufN(c), n: int(n)):<1> bool
