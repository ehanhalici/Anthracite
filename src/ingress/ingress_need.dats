(* The interpreter of effect requests (effect/need.sats): each Need(k) the pure core
   returns is fulfilled here, under the capability, and answered with an Answer(k) of the
   same kind. Every request is done exactly as the core did it before it stopped reading
   (the same system calls, the same logs), so moving a read behind a request changes no
   behaviour. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "os/files.sats"
staload "os/cstr.sats"
staload "os/diag.sats"
staload FS = "os/file_stamp.sats"
staload "os/vault_path.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
#include "ingress/ingress_door.hats"

(* Room of the path of a note's base, beside its virtual file. That file is named without a system
   call (os/files.sats, vfs_name_of); only a write asks for its folder (vfs_path_of). *)
macdef BASE_PATH_BYTES = 512
(* A directory listing stops after this many entries; the cut is logged (dir_listing_cut).
   It is far above every reader's own limit, so no reader sees a cut listing. *)
macdef DIR_LIST_MAX_ENTRIES = 1048576

fun head_of{k:int}(path: string, count: int(k)): FileRead =
    case+ text_file_read_head(path, count) of
    | ~TextFile(b) => FileBytes(b)
    | ~TextFileError(code) =>
        if not(path_exists(path)) then
            FileMissing()
        else
            FileRejected(IngressIoFailed())

fun source_stamp_of(path: string): SourceStamp = let
    val vfs = vfs_name_of(path)
    val shadow = path_stamp(buf_cstr(vfs))
    val active = shadow.exists andalso shadow.length > 0LL
    val s = (if active then shadow else path_stamp(path)): PathStamp
    val () = buf_free(vfs)
in
    @{
        exists = s.exists,
        seconds = s.seconds,
        nanoseconds = s.nanoseconds,
        length = s.length,
        device = s.device,
        inode = s.inode,
        shadow = active
    }
end

(* What the first bytes of a file say. A file that cannot be read says nothing: no image. *)
datatype Sniffed =
    | SniffedImage
    | SniffedNothing

(* The image sniff of ui_common's is_image_file: the first four bytes. *)
fun sniff_image(path: string): Sniffed =
    case+ text_file_read_head(path, 4) of
    | ~TextFileError(code) => SniffedNothing()
    | ~TextFile(h) => let
            val ok = image_signature(h)
            val () = buf_free(h)
        in
            if ok then SniffedImage() else SniffedNothing()
        end

(* Whether the note has an unsaved copy of its own (not empty): the virtual file of path. *)
fun has_shadow(path: string): bool = let
    val vfs = vfs_name_of(path)
    val vp = buf_cstr(vfs)
    val shadow = not(cstr_is_empty(vp)) andalso path_exists(vp)
    val () = buf_free(vfs)
in
    shadow
end

(* The state of a note on disk, its image kind not asked. *)
fun note_state_plain(path: string): NoteState = let
    val shadow = has_shadow(path)
in
    @{exists = path_exists(path), shadow = shadow, image = false}
end

(* The state of a note on disk with the sniff of its first bytes. *)
fun note_state_sniffed(path: string): NoteState = let
    val shadow = has_shadow(path)
    val image = (
        case+ sniff_image(path) of
        | SniffedImage() => true
        | SniffedNothing() => false
    ): bool
in
    @{exists = path_exists(path), shadow = shadow, image = image}
end

(* ---- Rejection lines -------------------------------------------------------------- *)

(* The one log line of a rejected outside value (effect/need.sats): the shell writes it. *)
implement ingress_reject(kind, e, fallback) = ingress_reject_in("", kind, e, fallback)

implement ingress_reject_in(group, name, e, fallback) =
    println!(
        "event=ingress kind=",
        group,
        name,
        " status=rejected reason=",
        ingress_error_name(e),
        " fallback=",
        fallback
    )

(* ---- A note's creation time ------------------------------------------------------

   A save writes a new file and renames it over the note, so the file system's birth time
   becomes that of the save. The note's own creation time is therefore carried in an
   extended attribute from one file to the next, and read before the birth time. A file
   system without user attributes loses it (logged). *)
fun attribute_creation(path: string, seconds: &llint >> _, nanoseconds: &SubSecond >> _): bool =
    case+ kept_birth_time(path, seconds, nanoseconds) of
    | BirthKept() => true
    | BirthNotKept() => false
    | BirthNoTimeRecord() => let
            val () = ingress_reject("birth_time_attribute", IngressMalformed(), "birth_time")
        in
            false
        end

(* false when neither the attribute nor the file system knows when path was created. *)
fun creation_of(path: string, seconds: &llint >> _, nanoseconds: &SubSecond >> _): bool =
    if attribute_creation(path, seconds, nanoseconds) then
        true
    else
        birth_time(path, seconds, nanoseconds)

fun keep_creation(path: string, seconds: llint, nanoseconds: SubSecond): void =
    case+ keep_birth_time(path, seconds, nanoseconds) of
    | ~EffectDone() => ()
    | ~EffectFailed(e) => ingress_reject("birth_time_attribute", e, "creation_time_reset")

(* The base of a note's unsaved edits lives beside its unsaved copy: from the path of the copy (it is
   consumed) that of the base; none for a copy without a path. *)
fun base_beside(vfs: Buf): Buf = let
    val vp = buf_cstr(vfs)
    var out: Buf = buf_make(BASE_PATH_BYTES)
    val () = buf_push_cstr(out, vp)
    val () =
        if not(cstr_is_empty(vp)) then
            buf_push_cstr_range(out, ".base", 0, 5)
        else
            ()
    val () = buf_terminate(out)
    val () = buf_free(vfs)
in
    out
end

(* An empty path names no note: nothing is written (IngressMissing). *)
fun write_base(pf: !Ingress | path: string, b: !Buf): Effected = let
    val bp = base_beside(vfs_path_of(path))
    val r = (
        if buf_len(bp) > 0 then
            ingress_write_file(pf | buf_cstr(bp), b)
        else
            EffectFailed(IngressMissing())
    ): Effected
    val () = buf_free(bp)
in
    r
end

(* The file at path (a C string, the unsaved copy or its base) is removed when it is there; a failed
   removal is reported. *)
fun forget_copy(path: string): void =
    if path_exists(path) then (
        case+ unlink_file(path) of
        | ~EffectDone() => ()
        | ~EffectFailed(_) => report_failure("vfs_unlink", path)
    ) else
        ()

fun forget_base(path: string): void = let
    val bp = base_beside(vfs_name_of(path))
    val () =
        if buf_len(bp) > 0 then
            forget_copy(buf_cstr(bp))
        else
            ()
in
    buf_free(bp)
end

fun read_base(pf: !Ingress | path: string): FileRead = let
    val bp = base_beside(vfs_name_of(path))
    val r = (
        if buf_len(bp) > 0 andalso path_exists(buf_cstr(bp)) then
            ingress_read_file(pf | buf_cstr(bp), INGRESS_NOTE_MAX_BYTES)
        else
            FileMissing()
    ): FileRead
    val () = buf_free(bp)
in
    r
end

(* The text of a note written to path, the note or its unsaved copy; a failure is logged. *)
fun text_write(pf: !Ingress | path: string, b: !Buf): Effected =
    case+ ingress_write_file(pf | path, b) of
    | ~EffectDone() => EffectDone()
    | ~EffectFailed(e) => let
            val () = log_error("DOC", "save_failed", path)
        in
            EffectFailed(e)
        end

(* The unsaved copy is written at every key: only its failure is logged. *)
fun write_shadow(pf: !Ingress | path: string, b: !Buf): Effected =
    if cstr_is_empty(path) then
        EffectFailed(IngressMissing())
    else let
        val vfs = vfs_path_of(path)
        val vp = buf_cstr(vfs)
        val r = (
            if not(cstr_is_empty(vp)) then
                text_write(pf | vp, b)
            else
                EffectFailed(IngressMissing())
        ): Effected
        val () = buf_free(vfs)
    in
        r
    end

fun forget_shadow(path: string): void = let
    val vfs = vfs_name_of(path)
    val vp = buf_cstr(vfs)
    val () = if cstr_is_empty(vp) then () else forget_copy(vp)
in
    buf_free(vfs)
end

(* The note itself, then its unsaved copy is removed (a failed removal is reported) with the base of
   the edits. A save that was not written keeps both: they are then the only copy of the edits. *)
fun write_physical(pf: !Ingress | path: string, b: !Buf): Effected =
    if cstr_is_empty(path) then
        EffectFailed(IngressMissing())
    else let
        var seconds: llint = 0LL
        var nanoseconds: SubSecond = 0
        (* read before the write: afterwards path is another file *)
        val known = creation_of(path, seconds, nanoseconds)
    in
        case+ text_write(pf | path, b) of
        | ~EffectDone() => let
                val () = log_info("DOC", "save_ok", path)
                val () =
                    if known then
                        keep_creation(path, seconds, nanoseconds)
                    else
                        ()
                val () = forget_shadow(path)
                val () = forget_base(path)
            in
                EffectDone()
            end
        | ~EffectFailed(e) => EffectFailed(e)
    end

(* ---- A note replaced only as it was known -------------------------------------------

   The caller read the note, compared it and made its new text; another program may write the note
   meanwhile. So the new text is written beside the note first, and the two files then change places
   in one step: what the note held at that moment is at hand and is compared again. If another
   program's bytes came out they go back under the note's name and the write is refused. What stays
   open is a program that had the note open before the step and writes into that file after the
   comparison. *)

(* The bytes of path up to and with its last '/'. *)
fun folder_end{n:nat} .<n>. (path: !Buf, n: int(n)): [r:nat | r <= n] int(r) =
    if n = 0 then
        0
    else if buf_byte_is(path, n - 1, 47) then
        n
    else
        folder_end(path, n - 1)

(* Where the new text waits: in the note's folder, since a change of places stays in one file system.
   The tree, the search and the watcher pass over dot names. *)
fun staged_beside(path: string): Buf = let
    val whole = need_path(path)
    val n = folder_end(whole, buf_len(whole))
    var out: Buf = buf_make(n + 16)
    val () = buf_push_cstr_range(out, path, 0, n)
    val () = buf_push_cstr(out, ".anthracite.tmp")
    val () = buf_terminate(out)
    val () = buf_free(whole)
in
    out
end

(* What the file at path holds against the bytes it is to hold. *)
datatype FileHolds =
    | HoldsThem
    (* other bytes, or bytes that cannot be read *)
    | HoldsOthers
    | HoldsNone

fun file_holds(pf: !Ingress | path: string, bytes: !Buf): FileHolds =
    case+ ingress_read_file(pf | path, INGRESS_NOTE_MAX_BYTES) of
    | ~FileBytes(now) => let
            val n = buf_len(bytes)
            val same = buf_len(now) = n andalso buf_range_eq(now, 0, bytes, 0, n)
            val () = buf_free(now)
        in
            if same then HoldsThem() else HoldsOthers()
        end
    | ~FileMissing() => HoldsNone()
    | ~FileRejected(e) => let
            val () = ingress_reject("note_replace", e, "not_replaced")
        in
            HoldsOthers()
        end

(* Whose file is at path, by the stamp of this program's. *)
datatype FileIs =
    | FileIsOurs
    | FileIsTheirs
    (* the system did not tell *)
    | FileIsUnknown

fun file_is(path: string, stamp: FileStamp): FileIs =
    case+ $FS.file_stamp(path) of
    | ~Some_vt(now) =>
        if file_stamp_same(now, stamp) then
            FileIsOurs()
        else
            FileIsTheirs()
    | ~None_vt() => FileIsUnknown()

(* Another program's file is at staged and the text of this one, known by its stamp, at path. The two
   change places again. If a still newer file came out then, that one goes back: its program wrote
   over ours. A note that was removed meanwhile gets the other program's file, unless a new one
   is there. A file that found no way back, or of which it is not known whose it is, stays at staged,
   and that is logged. *)
fun put_back(path: string, staged: string, stamp: FileStamp): void =
    case+ swap_paths(path, staged) of
    | ~EffectDone() => (
            case+ file_is(staged, stamp) of
            | FileIsOurs() => forget_copy(staged)
            | FileIsTheirs() => (
                    case+ swap_paths(path, staged) of
                    | ~EffectDone() => forget_copy(staged)
                    | ~EffectFailed(_) => report_failure("note_put_back", staged)
                )
            | FileIsUnknown() => report_failure("note_put_back", staged)
        )
    | ~EffectFailed(_) =>
        case+ rename_new(staged, path) of
        | ~EffectDone() => ()
        | ~EffectFailed(_) => report_failure("note_put_back", staged)

(* The staged text is not needed. *)
fun staged_dropped(staged: string, r: NoteReplaced): NoteReplaced = let
    val () = forget_copy(staged)
in
    r
end

(* The staged text renamed over the note: for a file system without a change of places, so another
   program's write between the comparison and the rename is not seen. *)
fun staged_renamed(path: string, staged: string, stamp: FileStamp): NoteReplaced =
    case+ rename_path(staged, path) of
    | ~EffectDone() => NoteReplaceDone(stamp, 1)
    | ~EffectFailed(e) => staged_dropped(staged, NoteReplaceFailed(e))

fun staged_over(
    pf: !Ingress | path: string,
    staged: string,
    stamp: FileStamp,
    was: !Buf
): NoteReplaced =
    case+ swap_paths(path, staged) of
    | ~EffectDone() => (
            case+ file_holds(pf | staged, was) of
            | HoldsThem() => staged_dropped(staged, NoteReplaceDone(stamp, 2))
            | HoldsOthers() => let
                    val () = put_back(path, staged, stamp)
                in
                    NoteReplaceForeign()
                end
            | HoldsNone() => let
                    val () = put_back(path, staged, stamp)
                in
                    NoteReplaceForeign()
                end
        )
    | ~EffectFailed(_) =>
        case+ file_holds(pf | path, was) of
        | HoldsThem() => staged_renamed(path, staged, stamp)
        | HoldsOthers() => staged_dropped(staged, NoteReplaceForeign())
        | HoldsNone() => staged_dropped(staged, NoteReplaceGone())

(* Nothing is at path. It takes two answers: path_exists also says no when the system did not tell, and a
   file that may not be opened is told as missing. *)
fun is_free(pf: !Ingress | path: string): bool =
    if path_exists(path) then
        false
    else
        case+ ingress_read_file(pf | path, INGRESS_NOTE_MAX_BYTES) of
        | ~FileMissing() => true
        | ~FileBytes(b) => let
                val () = buf_free(b)
            in
                false
            end
        | ~FileRejected(e) => let
                val () = ingress_reject("note_replace", e, "not_replaced")
            in
                false
            end

(* A note that is not there yet. *)
fun staged_new(pf: !Ingress | path: string, staged: string, stamp: FileStamp): NoteReplaced =
    case+ rename_new(staged, path) of
    | ~EffectDone() => NoteReplaceDone(stamp, 1)
    | ~EffectFailed(_) =>
        if is_free(pf | path) then
            staged_renamed(path, staged, stamp)
        else
            staged_dropped(staged, NoteReplaceForeign())

fun staged_placed(
    pf: !Ingress | path: string,
    staged: string,
    stamp: FileStamp,
    was: NoteWas
): NoteReplaced =
    case+ was of
    | ~NoteWasBytes(b) => let
            val r = staged_over(pf | path, staged, stamp, b)
            val () = buf_free(b)
        in
            r
        end
    | ~NoteWasAbsent() => staged_new(pf | path, staged, stamp)

(* The new text at staged with the note's creation time, and its stamp. *)
fun text_staged(pf: !Ingress | path: string, staged: string, b: !Buf): Option_vt(FileStamp) =
    case+ ingress_write_file(pf | staged, b) of
    | ~EffectDone() => let
            var seconds: llint = 0LL
            var nanoseconds: SubSecond = 0
            val () =
                if creation_of(path, seconds, nanoseconds) then
                    keep_creation(staged, seconds, nanoseconds)
                else
                    ()
        in
            $FS.file_stamp(staged)
        end
    | ~EffectFailed(_) => None_vt()

(* The end of a replacement, logged as the write of a note is. *)
fun replace_told(path: string, r: NoteReplaced): NoteReplaced = let
    val () = (
        case+ r of
        | NoteReplaceDone(_, _) => let
                val () = log_info("DOC", "save_ok", path)
                val () = forget_shadow(path)
            in
                forget_base(path)
            end
        | NoteReplaceForeign() => ()
        | NoteReplaceGone() => ()
        | NoteReplaceFailed(_) => log_error("DOC", "save_failed", path)
    ): void
in
    r
end

fun note_was_let_go(was: NoteWas): void =
    case+ was of
    | ~NoteWasBytes(b) => buf_free(b)
    | ~NoteWasAbsent() => ()

fun note_replace(pf: !Ingress | path: string, was: NoteWas, b: !Buf): NoteReplaced =
    if cstr_is_empty(path) then let
        val () = note_was_let_go(was)
    in
        NoteReplaceFailed(IngressMissing())
    end else let
        val staged = staged_beside(path)
        val sp = buf_cstr(staged)
        val r = (
            case+ text_staged(pf | path, sp, b) of
            | ~Some_vt(stamp) => staged_placed(pf | path, sp, stamp, was)
            | ~None_vt() => let
                    val () = note_was_let_go(was)
                in
                    staged_dropped(sp, NoteReplaceFailed(IngressIoFailed()))
                end
        ): NoteReplaced
        val () = buf_free(staged)
    in
        replace_told(path, r)
    end

fun write_to(pf: !Ingress | to: WriteTo, path: string, b: !Buf): Effected =
    case+ to of
    | WriteFile() => ingress_write_file(pf | path, b)
    | WriteNoteShadow() => write_shadow(pf | path, b)
    | WriteNotePhysical() => write_physical(pf | path, b)
    | WriteNoteBase() => write_base(pf | path, b)

(* The tree copy of the file tree's duplicate (as it was in ui_tree): a directory is made,
   then each entry ("." and ".." skipped) is copied, a subdirectory with its tree. A symbolic link
   is neither followed nor made again: it is logged and passed over. The copy ends, failed, at the
   first other entry that fails, and what it made is then removed (copy_undone). At most 16 levels
   and COPY_TREE_ENTRIES entries per directory: one more is refused, never passed over. *)
macdef COPY_TREE_DEPTH = 16
macdef COPY_TREE_ENTRIES = 65536

fun path_join(a: !Buf, name: !Buf): Buf = let
    val na = buf_len(a)
    var b: Buf = buf_make(na + buf_len(name) + 1)
    val () = append_whole(b, a)
    val () =
        if na > 0 andalso not(buf_byte_is(a, na - 1, 47)) then
            buf_push(b, 47)
        else
            ()
    val () = append_whole(b, name)
    val () = buf_terminate(b)
in
    b
end

(* How many levels a directory may still copy (at least one: itself). *)
typedef Levels = [d:pos] int(d)

(* The open directories of the copy, innermost first: handle, source, destination, the
   levels still allowed below it, the entries it may still read. *)
datavtype CopyStack(int) =
    | CopyStackNil(0) of ()
    | {s:nat} CopyStackCons(s + 1) of (ptr, Buf, Buf, Levels, Nat, CopyStack(s))

fun copy_stack_close{s:nat} .<s>. (st: CopyStack(s)): void =
    case+ st of
    | ~CopyStackNil() => ()
    | ~CopyStackCons(dp, src, dst, depth, rem, rest) => let
            val () = dir_close(dp)
            val () = buf_free(src)
            val () = buf_free(dst)
        in
            copy_stack_close(rest)
        end

(* The stack with one more directory open, or why there is none (the stack below is closed then:
   the copy ends). CopyNotMade: this copy made nothing at the destination, so what may be there is
   not its own. CopyMadeOnly: the destination is made, and the source could not be listed. *)
datavtype CopyOpen(int) =
    | {s:nat} CopyOpened(s) of (CopyStack(s))
    | {s:nat} CopyNotMade(s) of (IngressError)
    | {s:nat} CopyMadeOnly(s) of (IngressError)

fun copy_open_end{s:nat}(src: Buf, dst: Buf, below: CopyStack(s)): void = let
    val () = buf_free(src)
    val () = buf_free(dst)
in
    copy_stack_close(below)
end

(* A directory at depth levels left: made at dst, opened at src. *)
fun copy_open{s:nat}(depth: Nat, src: Buf, dst: Buf, below: CopyStack(s)): CopyOpen(s + 1) =
    if depth <= 0 then let
        val () = copy_open_end(src, dst, below)
    in
        CopyNotMade(IngressTooLarge())
    end else
        case+ make_dir(buf_cstr(dst)) of
        | ~EffectFailed(e) => let
                val () = copy_open_end(src, dst, below)
            in
                CopyNotMade(e)
            end
        | ~EffectDone() => let
                var dp: ptr?
            in
                case+ open_dir(buf_cstr(src), dp) of
                | ~DirIsOpen() =>
                    CopyOpened(CopyStackCons(dp, src, dst, depth, COPY_TREE_ENTRIES, below))
                | ~DirIsAbsent() => let
                        val () = copy_open_end(src, dst, below)
                    in
                        CopyMadeOnly(IngressMissing())
                    end
                | ~DirNotOpened(e) => let
                        val () = copy_open_end(src, dst, below)
                    in
                        CopyMadeOnly(e)
                    end
            end

(* Whether the listing itself told that an entry is a directory (a link never is one there). *)
datatype ToldKind =
    | ToldDir
    | NotTold

(* The copy ends, failed; copy_tree logs why and removes what was made. *)
fun copy_ended{s:nat}(e: IngressError, st: CopyStack(s)): Effected = let
    val () = copy_stack_close(st)
in
    EffectFailed(e)
end

fun copy_link_skipped(path: string): void =
    println!("event=ingress kind=copy_tree status=skipped reason=symbolic_link path=", path)

(* One entry of the innermost directory per step; the budget bounds the steps of one copy. The steps
   are one loop (fnx): a directory of any size is copied in the same stack. *)
fnx copy_steps{b,s:nat} .<b,5>. (budget: Budget(b), st: CopyStack(s)): Effected =
    case+ st of
    | ~CopyStackNil() => EffectDone()
    | CopyStackCons(_, _, _, _, _, _) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => copy_ended(IngressTooLarge(), st)
            | BudgetLeft() => copy_entry(budget, st)
        )

(* The next entry of the innermost directory, with a step left: the end of the directory, an entry,
   or a listing that broke off, which ends the copy. *)
and copy_entry{b,s:pos} .<b,4>. (budget: Budget(b), here: CopyStack(s)): Effected = let
    val+ CopyStackCons(dp, _, _, _, _, _) = here
    val room = bufn_make(DIR_NAME_BYTES)
    val entry = dir_next_entry(dp, room, DIR_NAME_BYTES)
    val name = buf_index_close(room)
in
    case+ entry of
    | ~DirNextFailed(e) => let
            (* what is not listed is not copied: the copy is not whole *)
            val () = buf_free(name)
        in
            copy_ended(e, here)
        end
    | ~DirNextEnd() => let
            val () = buf_free(name)
            val+ ~CopyStackCons(ended, src, dst, _, _, rest) = here
            val () = dir_close(ended)
            val () = buf_free(src)
            val () = buf_free(dst)
        in
            copy_steps(budget_spend(budget), rest)
        end
    | ~DirNextSub() => copy_met(budget, name, ToldDir(), here)
    | ~DirNextFile() => copy_met(budget, name, NotTold(), here)
    | ~DirNextUnknown() => copy_met(budget, name, NotTold(), here)
end

(* An entry of the innermost directory, when the directory may still have one. *)
and copy_met{b,s:pos} .<b,3>. (
    budget: Budget(b),
    name: Buf,
    told: ToldKind,
    here: CopyStack(s)
): Effected = let
    val+ @CopyStackCons(_, _, _, _, rem, _) = here
    val left = rem
in
    if left > 0 then let
        val () = rem := left - 1
        prval () = fold@(here)
    in
        copy_named(budget, name, told, here)
    end else let
        prval () = fold@(here)
        val () = buf_free(name)
    in
        copy_ended(IngressTooLarge(), here)
    end
end

(* The entry name of the innermost directory: a dot entry is passed over, a subdirectory opened
   below it, anything else copied as a file. *)
and copy_named{b,s:pos} .<b,2>. (
    budget: Budget(b),
    name: Buf,
    told: ToldKind,
    here: CopyStack(s)
): Effected = let
    val () = buf_trim_nul(name)
    val () = buf_terminate(name)
    val ns = buf_cstr(name)
in
    if cstr_same(ns, ".") orelse cstr_same(ns, "..") then let
        val () = buf_free(name)
    in
        copy_steps(budget_spend(budget), here)
    end else let
        val+ CopyStackCons(_, src, dst, depth, _, _) = here
        val below = depth - 1
        val c_src = path_join(src, name)
        val c_dst = path_join(dst, name)
        val () = buf_free(name)
    in
        case+ told of
        | ToldDir() => copy_below(budget, below, c_src, c_dst, here)
        | NotTold() => (
                case+ copy_file(buf_cstr(c_src), buf_cstr(c_dst)) of
                | ~EffectDone() => let
                        val () = buf_free(c_src)
                        val () = buf_free(c_dst)
                    in
                        copy_steps(budget_spend(budget), here)
                    end
                | ~EffectFailed(e) => copy_not_file(budget, e, below, c_src, c_dst, here)
            )
    end
end

(* An entry that was not copied as a file (copy_file takes a regular file alone, so only here, not
   once per file, is asked what the entry is): a link is passed over, a directory the listing did
   not tell of is opened, and anything else ends the copy. *)
and copy_not_file{b,s:pos} .<b,1>. (
    budget: Budget(b),
    e: IngressError,
    below: Nat,
    src: Buf,
    dst: Buf,
    here: CopyStack(s)
): Effected =
    if path_is_link(buf_cstr(src)) then let
        val () = copy_link_skipped(buf_cstr(src))
        val () = buf_free(src)
        val () = buf_free(dst)
    in
        copy_steps(budget_spend(budget), here)
    end else if path_is_dir(buf_cstr(src)) then
        copy_below(budget, below, src, dst, here)
    else let
        val () = buf_free(src)
        val () = buf_free(dst)
    in
        copy_ended(e, here)
    end

(* The subdirectory at src, opened below the innermost directory. *)
and copy_below{b,s:pos} .<b,0>. (
    budget: Budget(b),
    depth: Nat,
    src: Buf,
    dst: Buf,
    here: CopyStack(s)
): Effected =
    case+ copy_open(depth, src, dst, here) of
    | ~CopyOpened(st) => copy_steps(budget_spend(budget), st)
    | ~CopyNotMade(e) => EffectFailed(e)
    | ~CopyMadeOnly(e) => EffectFailed(e)

macdef COPY_TREE_BUDGET = 16777216

(* ---- A directory removed with everything below it ----------------------------------

   Each directory is listed and every entry ("." and ".." skipped) removed where the listing meets
   it: a subdirectory with its tree, anything else by its name, so a symbolic link goes and what it
   names stays. Every entry is meant in the directory that is open (open_dir_in), not by a path:
   a directory another program moves away or puts a link in place of leads nowhere else. An entry
   that cannot be removed is passed over and the walk goes on; its directory is then not empty,
   so neither that directory nor any above it goes. A listing that breaks off is logged and its
   directory taken as listed: an entry it did not tell of keeps the directory the same way. The
   end of the root's own removal therefore tells of the whole tree: EffectDone means nothing of
   it is left. *)

macdef REMOVE_TREE_BUDGET = 1073741824

(* The open directories of the removal, innermost first: handle, and name in the one around it (the
   root's: its path). *)
datavtype RemoveStack(int) =
    | RemoveStackNil(0) of ()
    | {s:nat} RemoveStackCons(s + 1) of (ptr, Buf, RemoveStack(s))

fun remove_stack_close{s:nat} .<s>. (st: RemoveStack(s)): void =
    case+ st of
    | ~RemoveStackNil() => ()
    | ~RemoveStackCons(dp, name, rest) => let
            val () = dir_close(dp)
            val () = buf_free(name)
        in
            remove_stack_close(rest)
        end

(* The directory the innermost one's entries are in: for the root none, its name is a path. *)
fun remove_place{s:nat}(st: !RemoveStack(s)): ptr =
    case+ st of
    | RemoveStackNil() => the_null_ptr
    | RemoveStackCons(dp, _, _) => dp

(* What the listing says an entry is. *)
datatype EntryKind =
    | EntryDir
    | EntryOther
    | EntryUntold

(* Whether the directory is open. The reason it is not is let go: an empty directory needs no listing
   to be removed, and the removal that is tried then says itself whether the directory stays. *)
fun handle_given{l:addr}(opening: DirOpening(l)): bool(l > null) =
    case+ opening of
    | ~DirIsOpen() => true
    | ~DirIsAbsent() => false
    | ~DirNotOpened(_) => false

(* The directory name of the innermost one open above the others; one that cannot be opened is removed
   at once when it is empty. *)
fun remove_open{s:pos}(name: Buf, below: RemoveStack(s)): [t:pos] RemoveStack(t) = let
    val place = remove_place(below)
    var dp: ptr?
in
    if handle_given(open_dir_in(place, buf_cstr(name), dp)) then
        RemoveStackCons(dp, name, below)
    else let
        (* a directory that stays keeps its parent: the root's removal tells *)
        val () = effect_free(remove_dir_in(place, buf_cstr(name)))
        val () = buf_free(name)
    in
        below
    end
end

(* The entry name of the innermost directory. unlink never removes a directory, so an entry of untold
   kind that is still there after it is taken as one; a link that stays is not entered. *)
fun remove_entry{s:pos}(name: Buf, kind: EntryKind, here: RemoveStack(s)): [t:pos] RemoveStack(t) =
    case+ kind of
    | EntryDir() => remove_open(name, here)
    | EntryOther() => let
            (* an entry that stays keeps its directory: the root's removal tells *)
            val () = effect_free(unlink_in(remove_place(here), buf_cstr(name)))
            val () = buf_free(name)
        in
            here
        end
    | EntryUntold() =>
        case+ unlink_in(remove_place(here), buf_cstr(name)) of
        | ~EffectDone() => let
                val () = buf_free(name)
            in
                here
            end
        | ~EffectFailed(_) => remove_open(name, here)

(* One entry of the innermost directory per step; the budget bounds the steps of one removal (a cut
   is logged and the removal fails). The steps are one loop (fnx), as the copy's. *)
fnx remove_steps{b:nat}{s:pos} .<b,2>. (budget: Budget(b), st: RemoveStack(s)): Effected =
    case+ budget_check(budget) of
    | BudgetExhausted() => let
            val () = println!(
                "event=ingress kind=remove_tree status=rejected reason=too_large fallback=partly_removed"
            )
            val () = remove_stack_close(st)
        in
            EffectFailed(IngressTooLarge())
        end
    | BudgetLeft() => let
            val+ @RemoveStackCons(dp, _, _) = st
            val room = bufn_make(DIR_NAME_BYTES)
            val entry = dir_next_entry(dp, room, DIR_NAME_BYTES)
            prval () = fold@(st)
            val name = buf_index_close(room)
        in
            case+ entry of
            | ~DirNextEnd() => let
                    val () = buf_free(name)
                in
                    remove_listed(budget, st)
                end
            | ~DirNextFailed(e) => let
                    val () = buf_free(name)
                    val () = ingress_reject("remove_tree", e, "dir_listing_cut")
                in
                    remove_listed(budget, st)
                end
            | ~DirNextSub() => remove_named(budget, name, EntryDir(), st)
            | ~DirNextFile() => remove_named(budget, name, EntryOther(), st)
            | ~DirNextUnknown() => remove_named(budget, name, EntryUntold(), st)
        end

(* The innermost directory, its entries all met: removed itself. *)
and remove_listed{b,s:pos} .<b,1>. (budget: Budget(b), st: RemoveStack(s)): Effected = let
    val+ ~RemoveStackCons(dp, name, rest) = st
    val () = dir_close(dp)
    val r = remove_dir_in(remove_place(rest), buf_cstr(name))
    val () = buf_free(name)
in
    case+ rest of
    | ~RemoveStackNil() => r
    | RemoveStackCons(_, _, _) => let
            (* a directory that stays keeps its parent: the root's removal tells *)
            val () = effect_free(r)
        in
            remove_steps(budget_spend(budget), rest)
        end
end

(* The entry name of the innermost directory: a dot entry is passed over. *)
and remove_named{b,s:pos} .<b,0>. (
    budget: Budget(b),
    name: Buf,
    kind: EntryKind,
    here: RemoveStack(s)
): Effected = let
    val () = buf_trim_nul(name)
    val () = buf_terminate(name)
    val ns = buf_cstr(name)
in
    if cstr_same(ns, ".") orelse cstr_same(ns, "..") then let
        val () = buf_free(name)
    in
        remove_steps(budget_spend(budget), here)
    end else
        remove_steps(budget_spend(budget), remove_entry(name, kind, here))
end

(* A root that is a symbolic link is refused, untouched: it is not opened, and no directory to
   remove. *)
fun remove_tree(root: !Buf): Effected = let
    val path = need_path_of(root)
    var dp: ptr?
in
    if handle_given(open_dir_in(the_null_ptr, buf_cstr(path), dp)) then
        remove_steps(budget_make(REMOVE_TREE_BUDGET), RemoveStackCons(dp, path, RemoveStackNil()))
    else let
        val r = remove_dir_in(the_null_ptr, buf_cstr(path))
        val () = buf_free(path)
    in
        r
    end
end

(* ---- The copy of a directory, whole or not at all ---------------------------------- *)

(* A copy that failed after it made its root at dst: the root is removed with everything below it,
   and the one line of the failure tells whether anything stays. A root that is a link by now is
   another program's: the removal refuses it. *)
fun copy_undone(dst: !Buf, e: IngressError): Effected = let
    val () = (
        case+ remove_tree(dst) of
        | ~EffectDone() => ingress_reject("copy_tree", e, "not_copied")
        | ~EffectFailed(_) => ingress_reject("copy_tree", e, "partial_copy_left")
    )
in
    EffectFailed(e)
end

fun copy_tree(depth: Nat, src: !Buf, dst: !Buf): Effected =
    case+ copy_open(depth, need_path_of(src), need_path_of(dst), CopyStackNil()) of
    | ~CopyOpened(st) => (
            case+ copy_steps(budget_make(COPY_TREE_BUDGET), st) of
            | ~EffectDone() => EffectDone()
            | ~EffectFailed(e) => copy_undone(dst, e)
        )
    | ~CopyNotMade(e) => let
            val () = ingress_reject("copy_tree", e, "not_copied")
        in
            EffectFailed(e)
        end
    | ~CopyMadeOnly(e) => copy_undone(dst, e)

fun run_op(pf: !Ingress | fop: FsOp): Effected =
    case+ fop of
    | ~FsMkdir(p) => let
            val r = ingress_mkdir(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            r
        end
    | ~FsCreateEmpty(p) => let
            val r = create_empty_file(buf_cstr(p))
            val () = buf_free(p)
        in
            r
        end
    | ~FsRename(a, b) => let
            val r = ingress_rename(pf | buf_cstr(a), buf_cstr(b))
            val () = buf_free(a)
            val () = buf_free(b)
        in
            r
        end
    | ~FsUnlink(p) => let
            val r = ingress_unlink(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            r
        end
    | ~FsRmdir(p) => let
            val r = ingress_rmdir(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            r
        end
    | ~FsRemoveTree(p) => let
            val r = remove_tree(p)
            val () = buf_free(p)
        in
            r
        end
    | ~FsCopyFile(a, b) => let
            val r = copy_file(buf_cstr(a), buf_cstr(b))
            val () = buf_free(a)
            val () = buf_free(b)
        in
            r
        end
    | ~FsCopyTree(a, b) => let
            val r = copy_tree(COPY_TREE_DEPTH, a, b)
            val () = buf_free(a)
            val () = buf_free(b)
        in
            r
        end

fun list_reverse{a,b:nat} .<a>. (xs: DirList(a), acc: DirList(b)): DirList(a + b) =
    case+ xs of
    | ~DirListNil() => acc
    | ~DirListCons(name, kind, rest) => list_reverse(rest, DirListCons(name, kind, acc))

(* A listing that did not reach the end of its directory: logged once, with the entries read until
   then (acc, the last one first). *)
fun list_cut{a:nat}(acc: DirList(a), e: IngressError): DirRead = let
    val () = ingress_reject("dir", e, "dir_listing_cut")
in
    DirCut(list_reverse(acc, DirListNil()), e)
end

(* The entries of an open directory in order; left bounds the listing. *)
fun list_entries{l,a:nat} .<l>. (
    pf: !Ingress | d: !IngressDir,
    left: int(l),
    acc: DirList(a)
): DirRead =
    if left = 0 then
        list_cut(acc, IngressTooLarge())
    else let
        var name = buf_make(INGRESS_NAME_MAX + 1)
        val entry = ingress_dir_next(pf | d, name)
    in
        case+ entry of
        | ~DirEnd() => let
                val () = buf_free(name)
            in
                DirListed(list_reverse(acc, DirListNil()))
            end
        | ~DirFailed(e) => let
                val () = buf_free(name)
            in
                list_cut(acc, e)
            end
        | ~DirFile() => list_entries(pf | d, left - 1, DirListCons(name, KindFile(), acc))
        | ~DirSub() => list_entries(pf | d, left - 1, DirListCons(name, KindDir(), acc))
    end

fun dir_of(pf: !Ingress | path: string): DirRead =
    case+ ingress_dir_open(pf | path) of
    | ~IngressDirAbsent() => DirMissing()
    | ~IngressDirRefused(e) => let
            val () = ingress_reject("dir", e, "dir_not_listed")
        in
            DirRefused(e)
        end
    | ~IngressDirOpened(d) => let
            val listed = list_entries(pf | d, DIR_LIST_MAX_ENTRIES, DirListNil())
            val () = ingress_dir_close(pf | d)
        in
            listed
        end

(* The time of path as an ordering listing reports it; born is cleared when a creation time was
   asked and the file system has none (the modification time stands in for it). *)
fun modified_of(path: string): @(llint, SubSecond) = let
    val s = path_stamp(path)
in
    @(s.seconds, s.nanoseconds)
end

fun born_of(path: string, born: &bool >> _): @(llint, SubSecond) = let
    var seconds: llint = 0LL
    var nanoseconds: SubSecond = 0
in
    if creation_of(path, seconds, nanoseconds) then
        @(seconds, nanoseconds)
    else let
        val () = born := false
    in
        modified_of(path)
    end
end

fun stamp_of(dir: !Buf, name: !Buf, kind: StampKind, born: &bool >> _): @(llint, SubSecond) =
    case+ kind of
    | StampNone() => @(0LL, 0)
    | StampModified() => let
            val p = path_join(dir, name)
            val t = modified_of(buf_cstr(p))
            val () = buf_free(p)
        in
            t
        end
    | StampCreated() => let
            val p = path_join(dir, name)
            val t = born_of(buf_cstr(p), born)
            val () = buf_free(p)
        in
            t
        end

fun stamped_reverse{x,y:nat} .<x>. (xs: StampedList(x), acc: StampedList(y)): StampedList(x + y) =
    case+ xs of
    | ~StampedNil() => acc
    | ~StampedCons(name, kind, s, ns, rest) =>
        stamped_reverse(rest, StampedCons(name, kind, s, ns, acc))

(* The listing with each entry's time, in the order the system listed it. *)
fun stamp_entries{l,a:nat} .<l>. (
    dir: !Buf,
    xs: DirList(l),
    kind: StampKind,
    born: &bool >> _,
    acc: StampedList(a)
): StampedList(l + a) =
    case+ xs of
    | ~DirListNil() => stamped_reverse(acc, StampedNil())
    | ~DirListCons(name, fkind, rest) => let
            val t = stamp_of(dir, name, kind, born)
        in
            stamp_entries(dir, rest, kind, born, StampedCons(name, fkind, t.0, t.1, acc))
        end

fun stamped_of{n:nat}(path: !Buf, xs: DirList(n), kind: StampKind): StampedList(n) = let
    var born: bool = true
    val r = stamp_entries(path, xs, kind, born, StampedNil())
    val () =
        if born then
            ()
        else
            ingress_reject("birth_time", IngressIoFailed(), "modification_time")
in
    r
end

fun stamped_dir_of(pf: !Ingress | path: !Buf, kind: StampKind): StampedRead =
    case+ dir_of(pf | buf_cstr(path)) of
    | ~DirMissing() => StampedMissing()
    | ~DirRefused(e) => StampedRefused(e)
    | ~DirListed(xs) => StampedListed(stamped_of(path, xs, kind))
    | ~DirCut(xs, e) => StampedCut(stamped_of(path, xs, kind), e)

fun resolve_of(vault: !Buf, rel: !Buf): Answer(nk_resolve) = let
    var dst = buf_make(64)
in
    case+ vault_resolve(vault, rel, dst) of
    | ~VaultSearchWhole() => AnswerResolve(dst)
    | ~VaultSearchCut(e) => AnswerResolveCut(dst, e)
    | ~VaultSearchUntold(e) => let
            val () = buf_free(dst)
        in
            AnswerResolveUntold(e)
        end
end

implement ingress_link_cut(e) = ingress_reject("vault_search", e, "dir_listing_cut")

fun media_of(vault: !Buf, sub: string, rel: !Buf): Option_vt(Buf) = let
    var found = buf_make(0)
    val hit = vault_media_file(vault, sub, rel, found)
in
    if hit then
        Some_vt(found)
    else let
        val () = buf_free(found)
    in
        None_vt()
    end
end

(* The source search reads (as search_results read it): the unsaved copy when it is not empty
   (or as the stamp named it), else the note; a file above limit is not read. *)
fun source_read{l:int}(effective: string, limit: int(l)): FileRead =
    if file_size(effective) > limit then
        FileRejected(IngressTooLarge())
    else
        case+ text_file_read(effective) of
        | ~TextFile(b) => FileBytes(b)
        | ~TextFileError(code) =>
            if not(path_exists(effective)) then
                FileMissing()
            else
                FileRejected(IngressIoFailed())

fun source_file_of{l:int}(path: string, limit: int(l), which: SourceWhich): FileRead =
    case+ which of
    | SourceNote() => source_read(path, limit)
    | SourceShadow() => let
            val vfs = vfs_name_of(path)
            val r = source_read(buf_cstr(vfs), limit)
            val () = buf_free(vfs)
        in
            r
        end
    | SourceAuto() => let
            val vfs = vfs_name_of(path)
            val vp = buf_cstr(vfs)
            val r = source_read((if file_size(vp) > 0 then vp else path), limit)
            val () = buf_free(vfs)
        in
            r
        end

(* A request's path as a C string (terminated in place: a path Buf has room for it). *)
fun path_str(p: !Buf): string = let
    val () = buf_terminate(p)
in
    buf_cstr(p)
end

implement ingress_answer(pf | n) =
    case+ n of
    | ~NeedNote(p) => let
            val r = ingress_read_note(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            AnswerNote(r)
        end
    | ~NeedFile(p, limit) => let
            val r = ingress_read_file(pf | buf_cstr(p), limit)
            val () = buf_free(p)
        in
            AnswerFile(r)
        end
    | ~NeedHead(p, count) => let
            val r = head_of(buf_cstr(p), count)
            val () = buf_free(p)
        in
            AnswerHead(r)
        end
    | ~NeedStat(p) => let
            val r = ingress_stat(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            AnswerStat(r)
        end
    | ~NeedStamp(p) => let
            val r = $FS.file_stamp(path_str(p))
        in
            AnswerStamp(r, p)
        end
    | ~NeedSourceStamp(p) => let
            val r = source_stamp_of(path_str(p))
        in
            AnswerSourceStamp(r, p)
        end
    | ~NeedNoteState(p, sniff) => let
            val r = (
                if sniff then
                    note_state_sniffed(buf_cstr(p))
                else
                    note_state_plain(buf_cstr(p))
            ): NoteState
            val () = buf_free(p)
        in
            AnswerNoteState(r)
        end
    | ~NeedDir(p) => let
            val r = dir_of(pf | path_str(p))
        in
            AnswerDir(r, p)
        end
    | ~NeedNoteBase(p) => let
            val r = read_base(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            AnswerNoteBase(r)
        end
    | ~NeedStampedDir(p, kind) => let
            val r = stamped_dir_of(pf | p, kind)
            val () = buf_free(p)
        in
            AnswerStampedDir(r)
        end
    | ~NeedWrite(to, p, b) => let
            val r = write_to(pf | to, buf_cstr(p), b)
            val () = buf_free(p)
            val () = buf_free(b)
        in
            AnswerWrite(r)
        end
    | ~NeedReplace(p, was, b) => let
            val r = note_replace(pf | buf_cstr(p), was, b)
            val () = buf_free(p)
            val () = buf_free(b)
        in
            AnswerReplace(r)
        end
    | ~NeedOp(fop) => AnswerOp(run_op(pf | fop))
    | ~NeedPause(us) => let
            val () = ingress_pause(pf | us)
        in
            AnswerPause()
        end
    | ~NeedResolve(v, r) => let
            val a = resolve_of(v, r)
            val () = buf_free(v)
            val () = buf_free(r)
        in
            a
        end
    | ~NeedMedia(v, sub, r) => let
            val m = media_of(v, sub, r)
            val () = buf_free(v)
            val () = buf_free(r)
        in
            AnswerMedia(m)
        end
    | ~NeedSourceFile(p, limit, which) => let
            val r = source_file_of(path_str(p), limit, which)
        in
            AnswerSourceFile(r, p)
        end

implement ingress_answer_all{k}{n}(pf | xs) = let
    fun walk{a,b:nat} .<a>. (
        pf: !Ingress | xs: Needs(k, a),
        acc: Answers(k, b)
    ): Answers(k, a + b) =
        case+ xs of
        | ~NeedsNil() => acc
        | ~NeedsCons(x, rest) => let
                val a = ingress_answer(pf | x)
            in
                walk(pf | rest, AnswersCons(a, acc))
            end
in
    answers_reverse(walk(pf | xs, AnswersNil()))
end
