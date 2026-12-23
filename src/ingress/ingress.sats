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
staload "effect/need.sats"
staload "data_ast/document/doc.sats"
staload "core_platform/input.sats"
staload "core_platform/x11.sats"
staload "core_platform/platform.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/arith.sats"

(* Capability to touch the outside world. src/main.dats opens it exactly once (ATS023). *)
absview Ingress

(* A worker thread's own capability: a view cannot be shared between threads, so each
   worker thread opens its own (ingress_worker_open below). *)
absview WorkerIngress

fun ingress_open(): (Ingress | void)
prfun ingress_close(pf: Ingress): void

(* A worker thread's own capability, opened once at the entry of the thread (the worker's
   counterpart of ingress_open: only src/ui_workspace/workers/worker_context.dats, once, rule
   ATS023) and closed when the thread ends. Jobs answer their requests under it. *)
fun ingress_worker_open(): (WorkerIngress | void)
prfun ingress_worker_close(w: WorkerIngress): void

(* ---- Files (phase 1) -------------------------------------------------------

   Every function below asks for the capability and returns a value the core can
   use as it is: the bytes of a whole file, a proven note text, a file kind with a
   natural size, a directory entry. A missing file is an ordinary outcome, not a
   rejection; a file that cannot be used is a FileRejected that the caller logs with
   ingress_reject under the name of the fallback it chooses. *)

(* The one log line of a rejection: kind is the input (config.font_px, note, resize ...),
   fallback the name of the behaviour chosen instead (none when it is dropped). *)
fun ingress_reject(kind: string, e: IngressError, fallback: string): void
(* The same line for a kind written in two parts, group and name (env. + the variable's
   name), so the kind is never built as a new string: the line is written without
   allocating (the arena's settings are read with it before the first allocation). *)
fun ingress_reject_in(group: string, name: string, e: IngressError, fallback: string): void

(* Whether an effect took place, for a caller with no other answer to a failure: the line of the
   rejection tells the reason (fallback=none). *)
fun ingress_told{d:bool}(kind: string, r: EffectEnd(d)): bool(d)

(* A whole file (FileRead, effect/need.sats). *)
fun ingress_read_file{l:int}(pf: !Ingress | path: string, limit: int(l)): FileRead

(* A note (NoteRead, effect/need.sats): valid UTF-8 checked here at the door. *)
fun ingress_read_note(pf: !Ingress | path: string): NoteRead

(* What is at a path (StatRead, effect/need.sats). *)
fun ingress_stat(pf: !Ingress | path: string): StatRead
fun ingress_is_dir(pf: !Ingress | path: string): bool
fun ingress_exists(pf: !Ingress | path: string): bool

(* Directory listing: one entry at a time into name (a file or a subdirectory),
   DirEnd after the last, DirFailed when the listing breaks off before it. The handle is linear: it
   is closed exactly once. *)
datavtype IngressDir =
    IngressDirOf of (ptr, Buf)

(* The open directory, no directory at the path, or why the one there could not be opened: what it
   holds is then not known, so it is never taken for a missing one. *)
datavtype IngressDirOpen =
    | IngressDirOpened of IngressDir
    | IngressDirAbsent of ()
    | IngressDirRefused of IngressError

fun ingress_dir_open(pf: !Ingress | path: string): IngressDirOpen
(* Entry names are at most this many bytes (a file name component). *)
#define INGRESS_NAME_MAX 255
fun ingress_dir_next(pf: !Ingress | d: !IngressDir, name: &Buf >> _): DirEntry
fun ingress_dir_close(pf: !Ingress | d: IngressDir): void

(* Output effects: the only writes, renames and deletions of the shell. Each
   answers how it ended (Effected, effect/need.sats). *)
(* The whole length of b becomes the file at path. *)
fun ingress_write_file(pf: !Ingress | path: string, b: !Buf): Effected
fun ingress_rename(pf: !Ingress | src: string, dst: string): Effected
fun ingress_unlink(pf: !Ingress | path: string): Effected
fun ingress_mkdir(pf: !Ingress | path: string): Effected
fun ingress_rmdir(pf: !Ingress | path: string): Effected

(* ---- Configuration (phase 3) ----------------------------------------------

   The configuration directory: $ANTHRACITE_CONFIG_DIR when it is set, otherwise
   $HOME/.config/anthracite (.config/anthracite under the working directory without
   HOME), made when it does not exist. dst becomes the path; EffectFailed when a directory
   cannot be made. Both variables are read through ingress_env: an empty one is rejected
   (logged) like a missing one, and a missing HOME is logged too (fallback
   config_dir_working_directory). *)
fun ingress_config_dir(pf: !Ingress | dst: &Buf >> Buf): Effected
(* A directory at path, made when it does not exist: EffectFailed when it cannot be made. *)
fun ingress_ensure_dir(pf: !Ingress | path: string): Effected

(* ---- X11 events (phase 2) -------------------------------------------------

   ingress_next_event reads one event from the display and decodes it once, here:
   the key id, its letter, the modifiers, the button, the point, the new window
   size, the typed text (filtered) and a pasted selection reach the shell as these
   typed values; nobody else reads the raw event. An event whose fields are out of
   range (a zero size, an unknown button or key code) is EvRejected: ingress has
   logged it once (ingress_reject, fallback=drop) and the loop drops it. *)

(* A selection request from another client: answered once, with the clipboard bytes. *)
datavtype SelRequest =
    SelRequestOf of (event)

datavtype EventOf(bool) =
    | EvNone(true) of ()
    | EvClose(true) of ()
    | EvExpose(true) of ()
    (* The window size, parsed once by the resize gate: 1..PX_MAX on each side. *)
    | EvResize(true) of (PxPos, PxPos)
    (* A key press that typed no text (or only its own control code). *)
    | EvKey(true) of (KeyPress)
    (* A key press that typed text: its bytes after the text filter, at least one. *)
    | {n:nat} EvText(true) of (KeyPress, BufN(n))
    | EvButton(true) of (Press, Pointer)
    | EvMotion(true) of (Spot)
    | EvWheel(true) of (Pointer)
    | EvSelRequest(true) of (SelRequest)
    (* The bytes of the requested selection (empty when the owner refused it). *)
    | {n:nat} EvPaste(true) of (BufN(n))
    | EvSelLost(true) of ()
    | EvSignalExit(true) of ()
    | EvRejected(false) of (IngressError)

(* Any event ingress read, and one the loop delivers to the application: every kind but
   EvRejected (the loop drops a rejected event; the index says which it is). *)
vtypedef Event = [d:bool] EventOf(d)
vtypedef DeliveredEvent = EventOf(true)

fun ingress_next_event(pf: !Ingress | p: !Plat): Event
(* The events queued on the display and ready to read; 0 when a termination signal came. *)
fun ingress_pending(pf: !Ingress | p: !Plat):<1> [n:nat] int(n)
(* Waits for an event (or another descriptor of plat_also_wake) for at most ms: how many are ready,
   or ~1 when the poll failed (the caller logs it). *)
fun ingress_wait(pf: !Ingress | p: !Plat, ms: WaitMs):<1> [r:int | r >= ~1] int(r)
fun ingress_event_kind{d:bool}(ev: !EventOf(d)): EvKind
fun ingress_event_free(ev: Event): void
(* Answers a selection request with the bytes of data. *)
fun ingress_answer_request(pf: !Ingress | p: !Plat, req: SelRequest, data: !Buf): void

(* The selection read of a paste holds at most this many bytes: the whole property
   the X server hands over in one read (2^20 32-bit units), so a paste is never cut. *)
#define INGRESS_PASTE_MAX_BYTES 4194305

(* The raw fields of one event, each read once by its gate: the word as it is when it is a value of
   the field, else the reject value of the field's type, which no decoder below takes for a value. *)

(* A screen coordinate (a window size, a pointer point): within PX_MAX either side of the origin, or
   PX_REJECTED, below every Px. *)
stadef PX_REJECTED = ~16777217
typedef PxRead = [v:int | PX_REJECTED <= v; v <= PX_MAX] int(v)

fun ingress_px_read{v:int}(v: int(v)): [r:int |
    (~PX_MAX <= v && v <= PX_MAX && r == v) || ((v < ~PX_MAX || v > PX_MAX) && r == PX_REJECTED)
] int(r)

(* The buttons the C side reports: 1-3 press and release, 4 and 5 turn the wheel. *)
datatype ButtonRead =
    | ReadLeft
    | ReadMiddle
    | ReadRight
    | ReadWheelUp
    | ReadWheelDown
    | ReadNoButton

fun ingress_button_read{b:int}(button: int(b)): ButtonRead

(* The key id made of the keysym (anth_ev_keysym), or KEY_CODE_REJECTED. *)
stadef KEY_CODE_REJECTED = ~1
typedef KeyCodeRead = [k:int | KEY_CODE_REJECTED <= k; k <= 283] int(k)

fun ingress_key_code_read{k:int}(k: int(k)): [r:int |
    (0 <= k && k <= 283 && r == k) || ((k < 0 || k > 283) && r == KEY_CODE_REJECTED)
] int(r)

(* The letter of a key (anth_ev_key_char): 0 when it has none, KEY_CHAR_REJECTED outside KeyChar. *)
stadef KEY_CHAR_REJECTED = ~1
typedef KeyCharRead = [c:int | KEY_CHAR_REJECTED <= c; c <= 122] int(c)

fun ingress_key_char_read{c:int}(c: int(c)): [r:int |
    (0 <= c && c <= 122 && r == c) || ((c < 0 || c > 122) && r == KEY_CHAR_REJECTED)
] int(r)

(* How many of a buffer's m bytes the C side says it wrote: a count in the buffer, TEXT_NEGATIVE, or
   TEXT_TOO_LARGE for one beyond it. *)
stadef TEXT_NEGATIVE = ~1
stadef TEXT_TOO_LARGE = ~2
typedef TextCount(m:int) = [n:int | TEXT_TOO_LARGE <= n; n <= m] int(n)

fun ingress_text_count{m:nat}{n:int}(cap: int(m), n: int(n)): [r:int |
    (0 <= n && n <= m && r == n) || (n < 0 && r == TEXT_NEGATIVE) || (n > m && r == TEXT_TOO_LARGE)
] int(r)

(* The modifiers of the unsigned word X reports the held keys in. *)
fun ingress_mods_of(state: uint): Mods

(* The decoders behind ingress_next_event, on the fields as their gates read them (contract tests). *)
fun ingress_resize_of(w: PxRead, h: PxRead): Event
fun ingress_pointer_of(kind: EvKind, button: ButtonRead, x: PxRead, y: PxRead, mods: Mods): Event
(* A key press: text holds the n raw bytes it typed (consumed). *)
fun ingress_key_of{m:nat | m <= SZ_MAX}(
    code: KeyCodeRead,
    letter: KeyCharRead,
    mods: Mods,
    text: BufN(m),
    n: TextCount(m)
): Event
(* Keeps tab, newline and printable bytes of the first n bytes of b, in place, and returns their
   count. A text with an escape byte, or an n that is no count in b, is rejected (logged, never a
   clamped count) and yields 0. *)
fun ingress_filter_text{m:nat | m <= SZ_MAX}(b: !BufN(m), n: TextCount(m)): [w:nat | w <= m] int(w)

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

fun ingress_args(pf: !Ingress | (*none*) ): RunMode
(* The parser behind ingress_args: count arguments (the program name included), the
   first two after the program name ("" when absent). Contract tests call it directly. *)
fun ingress_args_of(count: Nat, first: string, second: string): RunMode

(* One environment variable: set to a non-empty value, set but empty, or not set. *)
datavtype EnvRead =
    | {n:pos} EnvSet of (string(n))
    | EnvEmpty of ()
    | EnvUnset of ()

fun ingress_env(pf: !Ingress | name: string): EnvRead
(* A switch variable: "1" is on, "0" off, unset is unset_value; any other value (an empty
   one included) is rejected as env.<name> (logged once here) and takes unset_value under
   the name fallback. It allocates nothing (no EnvRead box), so it may be read before the
   arena is configured. *)
fun ingress_env_switch(pf: !Ingress | name: string, unset_value: bool, fallback: string): bool

(* The largest byte count a variable may name: beyond any address space, and small enough
   that reading one more digit (count * 10 + 9) stays inside a 64-bit llint. *)
stadef INGRESS_ENV_BYTES_MAX = 4611686018427387904

macdef INGRESS_ENV_BYTES_MAX = 4611686018427387904LL

(* A byte count read from the environment: given is true when the variable holds a count
   (bytes, 0..INGRESS_ENV_BYTES_MAX); false when it is not set (bytes 0, the caller's
   default, no log) or set to a value that is not a count (bytes 0, rejected and logged). *)
typedef EnvBytes = @{
    given = bool,
    bytes = [b:nat | b <= INGRESS_ENV_BYTES_MAX] llint(b)
}

(* A byte count variable: decimal digits only. An empty value or one with any other
   character is rejected as env.<name> (malformed), a count above INGRESS_ENV_BYTES_MAX as
   out_of_range; both are logged once here under the name fallback and read as not given.
   It allocates nothing, so it may be read before the arena is configured. *)
fun ingress_env_bytes(pf: !Ingress | name: string, fallback: string): EnvBytes
(* A path variable: its value when set, "" when unset (the caller's default). An empty
   value is rejected as env.<name> (logged once here, fallback) and reads as unset. *)
fun ingress_env_path(pf: !Ingress | name: string, fallback: string): string
(* The same on a worker thread, under the thread's capability. *)
fun ingress_worker_env_path(w: !WorkerIngress | name: string, fallback: string): string

(* The monotonic clock. *)
fun ingress_now(pf: !Ingress | (*none*) ): Instant
(* The same reading as seconds and nanoseconds (foundation/instant.sats, Tick). *)
fun ingress_tick(pf: !Ingress | (*none*) ): Tick
(* The resident memory of the process in KiB: 0 when the system does not report it. *)
fun ingress_rss_kb(pf: !Ingress | (*none*) ): [k:nat] int(k)
(* Waits about this many microseconds. *)
fun ingress_pause(pf: !Ingress | microseconds: Microseconds): void
(* Hands an external link to the desktop opener (xdg-open). *)
fun ingress_open_url(pf: !Ingress | url: string): void
(* The working directory as a terminated Buf, None when the system cannot state it. *)
fun ingress_cwd(pf: !Ingress | (*none*) ): Option_vt(Buf)

(* The single-instance lock: held (its file descriptor, released exactly once), held by
   another running instance (its pid when the lock file names one; a lock found held is asked for once
   more, 50 ms later, when its holder has written it), or not available and why (there is
   no configuration directory, or the lock file cannot be opened: the session runs without it). *)
datavtype InstanceLock =
    | LockHeld of ([d:nat] int(d))
    | LockBusy of (Option_vt(Nat))
    | LockUnavailable of (IngressError)

fun ingress_instance_lock(pf: !Ingress | path: string): InstanceLock
fun ingress_instance_release(pf: !Ingress | lock: InstanceLock): void

(* fontconfig: a monospace system face (the last resort for the primary face), or a face
   for Arabic text (the fallback face when none is loaded). The answer is the path of an
   existing file, or none. *)
datatype FontQuery =
      FontQueryMono
    | FontQueryArabic

datavtype FontPathRead =
    | FontPathFound of (Buf)
    | FontPathNone of ()

fun ingress_font_path(pf: !Ingress | q: FontQuery): FontPathRead

(* ---- Effect requests (phase 6) -------------------------------------------

   The pure core asks for the outside world with a typed request (Need(k),
   effect/need.sats) and resumes from the typed answer of the same kind. The shell
   fulfils each request here, through the functions above; a worker fulfils its job's
   requests with the capability the shell granted it for that job. A batch is fulfilled
   in order, in one pass. *)
fun ingress_answer{k:nat}(pf: !Ingress | n: Need(k)): Answer(k)
(* The one line of a link search that was cut (AnswerResolveCut, AnswerResolveUntold), written by who
   asked: a drawing that asks the same link again every frame writes it once. *)
fun ingress_link_cut(e: IngressError): void
fun ingress_worker_answer{k:nat}(pf: !WorkerIngress | n: Need(k)): Answer(k)
fun ingress_answer_all{k:nat}{n:nat}(pf: !Ingress | xs: Needs(k, n)): Answers(k, n)
fun ingress_worker_answer_all{k:nat}{n:nat}(pf: !WorkerIngress | xs: Needs(k, n)): Answers(k, n)
