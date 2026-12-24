(* The files: the one face of the program toward the file system, implemented by the backend of the
   operating system the program is built for (src/os_posix and src/os_linux together). Each function
   makes its system call, reads the answer once and hands on a typed value: an answer to a question
   is a bool, an effect says how it ended (Effected), a count carries its range. A buffer the system
   fills is passed with its capacity as a static fact, so it is never told of more room than there
   is. A path is UTF-8 with '/' between its parts, whatever the system writes. *)
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"

(* ---- Whole files ---------------------------------------------------------------- *)

(* The one whole-file reader of the program (stat, open, one read, close).
   src/ingress wraps it with the Ingress capability; a caller without the
   capability that still reads (listed in tools/lint/ingress.toml) uses it
   directly. TextFileError carries IngressMissing when the file cannot be stated or
   opened (missing, or a size above 2 GiB), IngressTooLarge when it is larger than
   limit, IngressIoFailed when the read fails or is short. *)
fun text_file_read(path: string):<1> TextFileResult
fun text_file_read_max{l:int}(path: string, limit: int(l)):<1> TextFileResult
(* The first bytes of a file, at most count (fewer when the file is shorter): a signature sniff. *)
fun text_file_read_head{k:int}(path: string, count: int(k)):<1> TextFileResult

(* The modification time, size and identity of a file; every field is 0 when it does not exist. *)
typedef PathStamp = @{
    exists = bool,
    seconds = lint,
    nanoseconds = SubSecond,
    length = lint,
    device = ullint,
    inode = ullint
}

fun path_stamp(path: string):<1> PathStamp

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
(* The files at a and b change places: b's is at a and what a held at that moment is at b, not lost
   and not guessed. a is never without a file. It fails, and changes nothing, when one of them is
   not there and on a file system that cannot. *)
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

(* The creation time kept in the file's metadata by keep_birth_time. Only BirthKept writes a time. *)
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
(* Ends the listing of an open directory. *)
fun dir_close(d: ptr):<!wrt> void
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

(* The working directory as a C string in dst: whether there is one. *)
fun working_directory{c,n:nat | n <= c}(dst: !BufN(c), n: int(n)):<1> bool
