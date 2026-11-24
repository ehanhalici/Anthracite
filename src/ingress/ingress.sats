(* Ingress: the only door between the outside world and the proven core.

   Every read from outside the process (files, X11 events, clipboard, environment,
   arguments, clock, fontconfig) and every write to it goes through a function of
   this module, and each of them asks for the linear capability `Ingress`. The
   capability is a view: it is erased at compile time, so holding it costs nothing,
   but the type checker makes sure no one without it reaches outside input.

   Only the imperative shell holds it (src/main.dats opens it once; the event loop and
   the application pass it down; module rule M006). The proven core never sees it, so
   it can only work on values that ingress has already turned into proven types, or on
   a visible Rejected result. This is the ATS2 counterpart of an IO monad. *)

staload "mem.sats"
staload "data_ast/document/doc.sats"

(* Capability to touch the outside world. src/main.dats opens it exactly once (ATS023). *)
absview Ingress

(* A worker thread's own capability, granted by the shell for one job and returned
   when the job ends: a view cannot be shared between threads. *)
absview WorkerIngress

fun ingress_open(): (Ingress | void)
prfun ingress_close(pf: Ingress): void

fun ingress_worker_grant(pf: !Ingress | (*none*)): (WorkerIngress | void)
prfun ingress_worker_return(pf: !Ingress, w: WorkerIngress): void

(* Why outside input was rejected. Every rejection is logged once by ingress
   (event=ingress status=rejected); the caller then picks a named fallback. *)
datatype IngressError =
  | IngressIoFailed
  | IngressMissing
  | IngressTooLarge
  | IngressBadUtf8
  | IngressOutOfRange
  | IngressMalformed

fun ingress_error_name(e: IngressError): string

(* The one log line of a rejection: kind is the input (config.font_px, note, resize ...),
   fallback the name of the behaviour the caller chose instead (none when it drops it). *)
fun ingress_reject(kind: string, e: IngressError, fallback: string): void

(* ---- Files (phase 1) -------------------------------------------------------

   Every function below asks for the capability and returns a value the core can
   use as it is: the bytes of a whole file, a proven note text, a file kind with a
   natural size, a directory entry. A missing file is an ordinary outcome, not a
   rejection; a file that cannot be used is a FileRejected that the caller logs with
   ingress_reject under the name of the fallback it chooses. *)

(* A whole file (Buf of its size, capacity size + 1), absent, or rejected. *)
datavtype FileRead =
  | FileBytes of Buf
  | FileMissing of ()
  | FileRejected of IngressError
fun ingress_read_file(pf: !Ingress | path: string, limit: int): FileRead

(* A note: its bytes enter a document only as a NoteText, valid UTF-8 checked here
   at the door (doc_note_admit). Invalid UTF-8 is IngressBadUtf8: the note is not
   opened and its file is not touched (fallback note_invalid_utf8). *)
datavtype NoteRead =
  | NoteRead of NoteText
  | NoteMissing of ()
  | NoteRejected of IngressError
(* Notes above this size are not opened (as doc_load). *)
#define INGRESS_NOTE_MAX_BYTES 50000000
fun ingress_read_note(pf: !Ingress | path: string): NoteRead

(* What is at a path: a file of a natural size, a directory, or nothing. A file whose
   size the system cannot state as an int (above 2 GiB, a failed stat) is rejected
   (IngressOutOfRange), never given a made-up size. *)
datatype FileKind = KindFile | KindDir
datavtype StatRead =
  | Stat of (FileKind, [n:nat] int(n))
  | StatMissing of ()
  | StatRejected of IngressError
fun ingress_stat(pf: !Ingress | path: string): StatRead
fun ingress_is_dir(pf: !Ingress | path: string): bool
fun ingress_exists(pf: !Ingress | path: string): bool

(* Directory listing: one entry at a time into name (a file or a subdirectory),
   DirEnd after the last. The handle is linear: it is closed exactly once. *)
datavtype IngressDir = IngressDirOf of (ptr, Buf)
datatype DirEntry = DirFile | DirSub | DirEnd
fun ingress_dir_open(pf: !Ingress | path: string): Option_vt(IngressDir)
(* Entry names are at most this many bytes (a file name component). *)
#define INGRESS_NAME_MAX 255
fun ingress_dir_next(pf: !Ingress | d: !IngressDir, name: &Buf >> _): DirEntry
fun ingress_dir_close(pf: !Ingress | d: IngressDir): void

(* Output effects: the only writes, renames and deletions of the shell. Each is
   true when it took effect. *)
fun ingress_write_file(pf: !Ingress | path: string, b: !Buf, n: int): bool
fun ingress_rename(pf: !Ingress | src: string, dst: string): bool
fun ingress_unlink(pf: !Ingress | path: string): bool
fun ingress_mkdir(pf: !Ingress | path: string): bool
fun ingress_rmdir(pf: !Ingress | path: string): bool
