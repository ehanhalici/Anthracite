(* Effect requests: how the pure core asks for the outside world (Ingress phase 6).

   The core never reads, writes or waits. When a step of its work needs something from
   outside (the bytes of a note, a file's stamp, a directory listing, a write), it returns
   a typed request, a Need(k), together with the state it will resume from. The shell
   (the holder of the Ingress capability: src/core_runtime, src/ui_workspace/application,
   src/ui_workspace/workers) fulfils it through the door, ingress_answer in
   src/ingress/ingress.sats, and hands the typed answer, an Answer(k) of the same kind k,
   back to the core's resume function. This is an effect handler in ATS2: the request and
   the answer are values, the kind index ties each answer to its request (a resume that
   takes an Answer(nk_note) can only be given the answer to a NeedNote), and the core
   stays a pure function of its inputs.

   This face is pure: it holds types, the constructors of requests and the release of
   answers, and nothing in it touches the outside world. The core may import it; the
   ingress face itself stays with the shell (module rule M006). *)

staload "mem.sats"
staload "foundation/instant.sats"

(* The nanoseconds of a file time past its whole seconds: below one second, as the kernel states
   them. The gate is where the system's record is read (os/answers.sats, sub_second). *)
typedef SubSecond = [n:nat | n < TICK_NANOS] int(n)

(* The length of a wait: at least one microsecond (a request to wait none is no request). *)
typedef Microseconds = [n:pos] int(n)

(* Note bytes admitted into a document: valid UTF-8, checked once at entry by
   doc_note_admit (data_ast/document/doc.sats; the door's ingress_read_note calls it and
   nothing else builds a NoteText). A note that is not valid UTF-8 is never opened and
   never rewritten: replacing its bytes with U+FFFD and saving would corrupt the user's
   file, so the bytes are dropped and the file is left untouched. *)
datavtype NoteText =
    NoteText of Buf

datavtype NoteAdmit =
      NoteAdmitted of NoteText
    | NoteInvalidUtf8 of ()

(* ---- What the door can answer -------------------------------------------------- *)

(* Why outside input was rejected. Every rejection is logged once (event=ingress
   status=rejected); the receiver then picks a named fallback. *)
datatype IngressError =
    | IngressIoFailed
    | IngressMissing
    | IngressTooLarge
    | IngressBadUtf8
    | IngressOutOfRange
    | IngressMalformed

fun ingress_error_name(e: IngressError):<> string

(* How an effect on the outside world ended: it took effect, or it failed with the reason the door
   can state. The index says which of the two a value is. The system calls behind an effect answer
   only that they failed (errno is not read), so their reason is IngressIoFailed and nothing finer
   is claimed; the other reasons are the door's own: IngressMissing for a request that names no
   path, IngressTooLarge for a tree beyond the copy's bounds. EffectDone holds no cell; a failure is
   one cell, freed by the match. The value is linear: a caller cannot drop a failure unseen. *)
datavtype EffectEnd(bool) =
    | EffectDone(true) of ()
    | EffectFailed(false) of IngressError

vtypedef Effected = [d:bool] EffectEnd(d)

fun effect_free{d:bool}(r: EffectEnd(d)):<> void

(* A whole file (Buf of its size, capacity size + 1), absent, or rejected. *)
datavtype FileRead =
    | FileBytes of Buf
    | FileMissing of ()
    | FileRejected of IngressError

fun file_read_free(r: FileRead):<!ntm,!ref,!wrt> void

(* A note: its bytes enter a document only as a NoteText, valid UTF-8 checked at the door
   (doc_note_admit). Invalid UTF-8 is IngressBadUtf8: the note is not opened and its file
   is not touched (fallback note_invalid_utf8). *)
datavtype NoteRead =
    | NoteRead of NoteText
    | NoteMissing of ()
    | NoteRejected of IngressError

fun note_read_free(r: NoteRead):<!ntm,!ref,!wrt> void

(* Notes above this size are not opened. *)
#define INGRESS_NOTE_MAX_BYTES 50000000

(* What is at a path: a file of a natural size, a directory, or nothing. A file whose size
   the system cannot state as an int (above 2 GiB, a failed stat) is rejected
   (IngressOutOfRange), never given a made-up size. *)
datatype FileKind =
      KindFile
    | KindDir

(* What is at a path: a directory, a file and its size, a file whose size could not be read as a count
   (and why), or nothing. *)
datavtype StatRead =
    | StatDir of ()
    | StatFile of Nat
    | StatFileUnsized of IngressError
    | StatMissing of ()

fun stat_exists(r: !StatRead):<> bool
fun stat_is_dir(r: !StatRead):<> bool
fun stat_read_free(r: StatRead):<> void

(* One entry of a directory being read entry by entry (ingress_dir_next), the end, or why the
   listing broke off before it: entries may then be missing. Linear, as EffectEnd is: only a failure
   holds a cell, and no reader can take it for the end. *)
datavtype DirEntry =
    | DirFile of ()
    | DirSub of ()
    | DirEnd of ()
    | DirFailed of IngressError

(* A whole directory listing, in the order the system returned it: each entry's name (at
   most INGRESS_NAME_MAX bytes, "." and ".." included as the system reports them) and
   whether it is a subdirectory. *)
datavtype DirList(int) =
    | DirListNil(0) of ()
    | {n:nat} DirListCons(n + 1) of (Buf, FileKind, DirList(n))

(* DirCut: the entries read before the listing broke off, and why it did: others may be missing.
   DirRefused: the directory is there and could not be opened, so what it holds is not known. *)
datavtype DirRead =
    | {n:nat} DirListed of (DirList(n))
    | {n:nat} DirCut of (DirList(n), IngressError)
    | DirMissing of ()
    | DirRefused of IngressError

fun dir_list_free{n:nat}(xs: DirList(n)):<!ntm,!ref,!wrt> void
fun dir_read_free(r: DirRead):<!ntm,!ref,!wrt> void

(* A directory listing whose entries carry a time (seconds, nanoseconds), for a reader that
   orders them: none (both 0), the last modification, or the creation time (the one a note's
   saves carry over, else the birth time). A file system without birth times gives the
   modification time instead (logged). *)
datatype StampKind =
      StampNone
    | StampModified
    | StampCreated

datavtype StampedList(int) =
    | StampedNil(0) of ()
    | {n:nat} StampedCons(n + 1) of (Buf, FileKind, llint, SubSecond, StampedList(n))

(* The endings of a DirRead: StampedCut holds the entries read before the listing broke off. *)
datavtype StampedRead =
    | {n:nat} StampedListed of (StampedList(n))
    | {n:nat} StampedCut of (StampedList(n), IngressError)
    | StampedMissing of ()
    | StampedRefused of IngressError

fun stamped_list_free{n:nat}(xs: StampedList(n)):<!ntm,!ref,!wrt> void

(* The bytes of a file, as the system counts them: any number of 64 bits. *)
typedef FileLength = [v:int | ~9223372036854775808 <= v; v <= 9223372036854775807] llint(v)

(* File identity as the system reports it (os/file_stamp.sats): an equal stamp is the same
   unchanged file. *)
typedef FileStamp = @{
    seconds = llint,
    nanoseconds = SubSecond,
    length = FileLength,
    device = ullint,
    inode = ullint
}

fun file_stamp_same(a: FileStamp, b: FileStamp):<1> bool

(* The stamp of a note's source as a reader sees it: its unsaved copy (the virtual file under
   /dev/shm/anthracite) when that exists and is not empty, otherwise the file itself; exists
   is false when there is nothing to stamp. *)
typedef SourceStamp = @{
    exists = bool,
    seconds = llint,
    nanoseconds = SubSecond,
    length = FileLength,
    device = ullint,
    inode = ullint,
    shadow = bool
}

fun source_stamp_same(a: SourceStamp, b: SourceStamp):<1> bool

(* Which file a note's source is read from: the unsaved copy when it is not empty, else the
   note (SourceAuto, the door looks); or the one a SourceStamp already named. *)
datatype SourceWhich =
      SourceAuto
    | SourceShadow
    | SourceNote

(* Whether a note is on disk, whether it has an unsaved copy (the virtual file exists), and,
   when the request asked to sniff, whether its first bytes are an image signature (PNG,
   JPEG, BMP: image_signature); image is false when not asked. *)
typedef NoteState = @{
    exists = bool,
    shadow = bool,
    image = bool
}

(* The first bytes of a file are those of a PNG, JPEG or BMP image (at least 4 bytes). *)
fun image_signature(head: !Buf):<1> bool

(* Where a write goes: the file itself; a note's unsaved copy (its virtual file); or the note
   itself, after which its unsaved copy is removed. The door logs a failed write of either as
   DOC save_failed, and a written note (not its copy) as DOC save_ok. *)
datatype WriteTo =
      WriteFile
    | WriteNoteShadow
    | WriteNotePhysical
    (* the base of a note's unsaved edits, kept beside its unsaved copy *)
    | WriteNoteBase

(* What a note held when its new text was made: a replacement goes over that and nothing else. *)
datavtype NoteWas =
    | NoteWasBytes of (Buf)
    | NoteWasAbsent of ()

(* The changes of one path a write of this program still has the watcher tell of. *)
typedef OwnChanges = [n:nat | n <= 2] int(n)

(* How the replacement of a note ended. NoteReplaceDone: the stamp of the file written, taken before it
   had the note's name, so it is never another program's (one that was copied into the note is compared after it was
   asked for), and the changes of the path it made.
   NoteReplaceBoth: that too, and the path of the note (a C string) that holds what another program wrote
   into this one meanwhile and could not get back. In every other end the note is as its last writer left
   it: other bytes than those it was to hold (NoteReplaceForeign), no note where one was
   (NoteReplaceGone), or the new text could not be written. *)
datavtype NoteReplaced =
    | NoteReplaceDone of (FileStamp, OwnChanges)
    | NoteReplaceBoth of (FileStamp, OwnChanges, Buf)
    | NoteReplaceForeign of ()
    | NoteReplaceGone of ()
    | NoteReplaceFailed of IngressError

(* The other output effects on the file system; each answers how it ended (Effected). *)
datavtype FsOp =
    | FsMkdir of (Buf)
    | FsCreateEmpty of (Buf)
    | FsRename of (Buf, Buf)
    | FsUnlink of (Buf)
    | FsRmdir of (Buf)
    | FsRemoveTree of (Buf)
    | FsCopyFile of (Buf, Buf)
    (* src, dst: a directory with everything below it (16 levels, MAX_DIR_ENTRIES entries per
     directory); it fails at the first entry that cannot be copied. *)
    | FsCopyTree of (Buf, Buf)

(* ---- Requests and answers -------------------------------------------------------- *)

stadef nk_note = 0
stadef nk_file = 1
stadef nk_head = 2
stadef nk_stat = 3
stadef nk_stamp = 4
stadef nk_source = 5
stadef nk_state = 6
stadef nk_dir = 7
stadef nk_write = 8
stadef nk_op = 9
stadef nk_pause = 10
stadef nk_resolve = 11
stadef nk_media = 12
stadef nk_srcfile = 13
stadef nk_stamped = 14
stadef nk_base = 15
stadef nk_replace = 16

(* Every path in a request is an owned, terminated Buf (need_path / need_path_of). *)
datavtype Need(int) =
    (* A note through doc_note_admit (its unsaved copy when there is one). *)
    | NeedNote(nk_note) of (Buf)
    (* A whole file of at most limit bytes. *)
    | NeedFile(nk_file) of (Buf, [l:int] int(l))
    (* The first count bytes of a file (fewer when it is shorter). *)
    | NeedHead(nk_head) of (Buf, [k:int] int(k))
    | NeedStat(nk_stat) of (Buf)
    | NeedStamp(nk_stamp) of (Buf)
    | NeedSourceStamp(nk_source) of (Buf)
    (* path, sniff: read the first bytes for an image signature too. *)
    | NeedNoteState(nk_state) of (Buf, bool)
    | NeedDir(nk_dir) of (Buf)
    | NeedStampedDir(nk_stamped) of (Buf, StampKind)
    (* the base kept for a note's unsaved edits, absent when there is none *)
    | NeedNoteBase(nk_base) of (Buf)
    (* where, path, bytes: the whole length of bytes is written. *)
    | NeedWrite(nk_write) of (WriteTo, Buf, Buf)
    (* path, what the note held, its new text: logged and followed by the removal of the unsaved copy
     as a WriteNotePhysical is. *)
    | NeedReplace(nk_replace) of (Buf, NoteWas, Buf)
    | NeedOp(nk_op) of (FsOp)
    (* A wait of about this many microseconds. *)
    | NeedPause(nk_pause) of (Microseconds)
    (* A vault-relative link target (os/vault_path vault_resolve): vault, rel. *)
    | NeedResolve(nk_resolve) of (Buf, Buf)
    (* vault/sub + rel when that file exists (os/vault_path vault_media_file): vault, sub, rel. *)
    | NeedMedia(nk_media) of (Buf, string, Buf)
    (* A note's source for search, raw (not checked as UTF-8): path, limit, which file. *)
    | NeedSourceFile(nk_srcfile) of (Buf, [l:int] int(l), SourceWhich)

datavtype Answer(int) =
    | AnswerNote(nk_note) of (NoteRead)
    | AnswerFile(nk_file) of (FileRead)
    | AnswerHead(nk_head) of (FileRead)
    | AnswerStat(nk_stat) of (StatRead)
    (* A stamp, a listing and a source hand the request's path back with the answer, so a walk
     that goes on with that path does not copy it. *)
    | AnswerStamp(nk_stamp) of (Option_vt(FileStamp), Buf)
    | AnswerSourceStamp(nk_source) of (SourceStamp, Buf)
    | AnswerNoteState(nk_state) of (NoteState)
    | AnswerDir(nk_dir) of (DirRead, Buf)
    | AnswerStampedDir(nk_stamped) of (StampedRead)
    | AnswerNoteBase(nk_base) of (FileRead)
    | AnswerWrite(nk_write) of (Effected)
    | AnswerReplace(nk_replace) of (NoteReplaced)
    | AnswerOp(nk_op) of (Effected)
    | AnswerPause(nk_pause) of ()
    | AnswerResolve(nk_resolve) of (Buf)
    (* what the link names was found, by a search that did not see every directory: why *)
    | AnswerResolveCut(nk_resolve) of (Buf, IngressError)
    (* nothing was found by such a search: the note may be there, so there is no path to give *)
    | AnswerResolveUntold(nk_resolve) of IngressError
    | AnswerMedia(nk_media) of (Option_vt(Buf))
    | AnswerSourceFile(nk_srcfile) of (FileRead, Buf)

(* The payload of an answer of each kind. *)
fun answer_note(a: Answer(nk_note)):<> NoteRead
fun answer_file(a: Answer(nk_file)):<> FileRead
fun answer_head(a: Answer(nk_head)):<> FileRead
fun answer_stat(a: Answer(nk_stat)):<> StatRead
fun answer_stamp(a: Answer(nk_stamp)):<!ntm,!ref,!wrt> Option_vt(FileStamp)
fun answer_source_stamp(a: Answer(nk_source)):<!ntm,!ref,!wrt> SourceStamp
fun answer_note_state(a: Answer(nk_state)):<> NoteState
fun answer_dir(a: Answer(nk_dir)):<!ntm,!ref,!wrt> DirRead
fun answer_stamped_dir(a: Answer(nk_stamped)):<> StampedRead
fun answer_note_base(a: Answer(nk_base)):<> FileRead
fun answer_written(a: Answer(nk_write)):<> Effected
fun answer_replaced(a: Answer(nk_replace)):<> NoteReplaced
fun answer_done(a: Answer(nk_op)):<> Effected
fun answer_paused(a: Answer(nk_pause)):<> void
fun answer_media(a: Answer(nk_media)):<> Option_vt(Buf)
(* Answers that hand the request's path back. *)
fun answer_stamp_at(a: Answer(nk_stamp)):<> @(Option_vt(FileStamp), Buf)
fun answer_source_stamp_at(a: Answer(nk_source)):<> @(SourceStamp, Buf)
fun answer_dir_at(a: Answer(nk_dir)):<> @(DirRead, Buf)
fun answer_source_file_at(a: Answer(nk_srcfile)):<> @(FileRead, Buf)

fun need_free{k:nat}(n: Need(k)):<!ntm,!ref,!wrt> void
fun answer_free{k:nat}(a: Answer(k)):<!ntm,!ref,!wrt> void

(* A terminated owned copy of a path, for a request. *)
fun need_path(s: string):<1> Buf
fun need_path_of(b: !Buf):<1> Buf
(* The same bytes for the same path as n writes, over a note that held was. *)
fun need_replace(n: Need(nk_write), was: NoteWas):<> Need(nk_replace)
(* The path of name in the directory dir: dir, a '/' and name. *)
fun need_path_in(dir: string, name: string):<1> Buf

(* Requests of one kind asked together (every open tab, every note of a directory), and
   their answers in the same order: the shell fulfils a batch in one pass, so the core is
   re-entered once per batch, not once per request. *)
datavtype Needs(int,int) =
    | {k:nat} NeedsNil(k, 0) of ()
    | {k:nat}{n:nat} NeedsCons(k, n + 1) of (Need(k), Needs(k, n))

datavtype Answers(int,int) =
    | {k:nat} AnswersNil(k, 0) of ()
    | {k:nat}{n:nat} AnswersCons(k, n + 1) of (Answer(k), Answers(k, n))

fun needs_free{k:nat}{n:nat}(xs: Needs(k, n)):<!ntm,!ref,!wrt> void
fun answers_free{k:nat}{n:nat}(xs: Answers(k, n)):<!ntm,!ref,!wrt> void
fun needs_reverse{k:nat}{n:nat}(xs: Needs(k, n)):<> Needs(k, n)
fun answers_reverse{k:nat}{n:nat}(xs: Answers(k, n)):<> Answers(k, n)
