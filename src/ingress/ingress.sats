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
staload "core_platform/input.sats"
staload "core_platform/x11.sats"
staload "core_platform/platform.sats"
staload "foundation/instant.sats"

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

(* ---- Configuration (phase 3) ----------------------------------------------

   The configuration directory: $ANTHRACITE_CONFIG_DIR when it is set, otherwise
   $HOME/.config/anthracite (.config/anthracite under the working directory without
   HOME), made when it does not exist. dst becomes the path; false when a directory
   cannot be made. Both variables are read through ingress_env: an empty one is rejected
   (logged) like a missing one, and a missing HOME is logged too (fallback
   config_dir_working_directory). *)
fun ingress_config_dir(pf: !Ingress | dst: &Buf >> Buf): bool
(* A directory at path, made when it does not exist: false when it cannot be made. *)
fun ingress_ensure_dir(pf: !Ingress | path: string): bool

(* ---- X11 events (phase 2) -------------------------------------------------

   ingress_next_event reads one event from the display and decodes it once, here:
   the key id, its letter, the modifiers, the button, the point, the new window
   size, the typed text (filtered) and a pasted selection reach the shell as these
   typed values; nobody else reads the raw event. An event whose fields are out of
   range (a zero size, an unknown button or key code) is EvRejected: ingress has
   logged it once (ingress_reject, fallback=drop) and the loop drops it. *)

(* A selection request from another client: answered once, with the clipboard bytes. *)
datavtype SelRequest = SelRequestOf of (event)

datavtype Event =
  | EvNone of ()
  | EvClose of ()
  | EvExpose of ()
  | EvResize of ([w:pos] int(w), [h:pos] int(h))
  (* A key press that typed no text (or only its own control code). *)
  | EvKey of (KeyPress)
  (* A key press that typed text: its bytes after the text filter, at least one. *)
  | {n:nat} EvText of (KeyPress, BufN(n))
  | EvButton of (Press, Pointer)
  | EvMotion of (Spot)
  | EvWheel of (Pointer)
  | EvSelRequest of (SelRequest)
  (* The bytes of the requested selection (empty when the owner refused it). *)
  | {n:nat} EvPaste of (BufN(n))
  | EvSelLost of ()
  | EvSignalExit of ()
  | EvRejected of (IngressError)

fun ingress_next_event(pf: !Ingress | p: !Plat): Event
fun ingress_event_kind(ev: !Event): EvKind
fun ingress_event_free(ev: Event): void
(* Answers a selection request with the first n bytes of data. *)
fun ingress_answer_request(pf: !Ingress | p: !Plat, req: SelRequest, data: !Buf, n: int): void

(* The selection read of a paste holds at most this many bytes: the whole property
   the X server hands over in one read (2^20 32-bit units), so a paste is never cut. *)
#define INGRESS_PASTE_MAX_BYTES 4194305

(* The decoders behind ingress_next_event, on the raw fields of one event (contract tests). *)
fun ingress_mods_of(state: int): Mods
fun ingress_resize_of(w: int, h: int): Event
fun ingress_pointer_of(kind: EvKind, button: int, x: int, y: int, state: int): Event
(* A key press: code from the keysym (anth_ev_keysym), ch its letter (anth_ev_key_char),
   text the n raw bytes it typed (consumed). *)
fun ingress_key_of(code: int, ch: int, state: int, text: Buf, n: int): Event
(* Keeps tab, newline and printable bytes of the first n bytes of b, in place, and
   returns their count. A text with an escape byte, or an n beyond the capacity or
   negative, is rejected (logged) and yields 0. *)
fun ingress_filter_text(b: &Buf >> _, n: int): [w:nat] int(w)

(* ---- Process: arguments, environment, clock, lock, fontconfig (phase 4) ---

   The command line is parsed once, the environment is read by name into a typed
   EnvRead, the clock is read as an Instant, the single-instance lock and fontconfig
   answer with typed values. A variable that is not set is an ordinary outcome (the
   caller's named default, no log); a variable set to a value the caller cannot use is
   rejected (ingress_reject) and the caller's named fallback is taken. *)

(* How the process was started: a session (with the vault named by the first argument,
   if any), the self test (--selftest), or a fold dump of one note (--fold-dump path). *)
datavtype RunMode =
  | RunNormal of (Option_vt(string))
  | RunSelfTest of ()
  | RunFoldDump of (string)
fun ingress_args(pf: !Ingress | (*none*)): RunMode
(* The parser behind ingress_args: count arguments (the program name included), the
   first two after the program name ("" when absent). Contract tests call it directly. *)
fun ingress_args_of(count: int, first: string, second: string): RunMode
fun ingress_run_mode_free(m: RunMode): void

(* One environment variable: set to a non-empty value, set but empty, or not set. *)
datavtype EnvRead =
  | {n:pos} EnvSet of (string(n))
  | EnvEmpty of ()
  | EnvUnset of ()
fun ingress_env(pf: !Ingress | name: string): EnvRead
(* A switch variable: "1" is on, "0" off, unset is unset_value; any other value (an empty
   one included) is rejected as env.<name> (logged once here) and takes unset_value under
   the name fallback. *)
fun ingress_env_switch(pf: !Ingress | name: string, unset_value: bool, fallback: string): bool
(* A path variable: its value when set, "" when unset (the caller's default). An empty
   value is rejected as env.<name> (logged once here, fallback) and reads as unset. *)
fun ingress_env_path(pf: !Ingress | name: string, fallback: string): string

(* The monotonic clock. *)
fun ingress_now(pf: !Ingress | (*none*)): Instant
(* A time source for a core loop that keeps a time budget (foundation/instant.sats). *)
fun ingress_clock(pf: !Ingress | (*none*)): Clock
(* The resident memory of the process in KiB: 0 when the system does not report it. *)
fun ingress_rss_kb(pf: !Ingress | (*none*)): [k:nat] int(k)
(* Waits about this many microseconds (none for a negative count). *)
fun ingress_pause(pf: !Ingress | microseconds: int): void
(* Hands an external link to the desktop opener (xdg-open). *)
fun ingress_open_url(pf: !Ingress | url: string): void
(* The working directory as a terminated Buf, None when the system cannot state it. *)
fun ingress_cwd(pf: !Ingress | (*none*)): Option_vt(Buf)

(* The single-instance lock: held (its file descriptor, released exactly once), held by
   another running instance (its pid when the lock file names one), or not available (the
   lock file cannot be opened: the session runs without it). *)
datavtype InstanceLock =
  | LockHeld of (int)
  | LockBusy of (Option_vt(Nat))
  | LockUnavailable of ()
fun ingress_instance_lock(pf: !Ingress | path: string): InstanceLock
fun ingress_instance_release(pf: !Ingress | lock: InstanceLock): void

(* fontconfig: a monospace system face (the last resort for the primary face), or a face
   for Arabic text (the fallback face when none is loaded). The answer is the path of an
   existing file, or none. *)
datatype FontQuery = FontQueryMono | FontQueryArabic
datavtype FontPathRead =
  | FontPathFound of (Buf)
  | FontPathNone of ()
fun ingress_font_path(pf: !Ingress | q: FontQuery): FontPathRead
