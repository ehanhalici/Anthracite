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
staload "os/beside_names.sats"
staload "os/files.sats"
staload "os/tree_removal.sats"
staload "os/cstr.sats"
staload "os/diag.sats"
staload FS = "os/file_stamp.sats"
staload "os/vault_path.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/note_recovery.sats"
#include "ingress/ingress_door.hats"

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
   comparison.

   Nothing beside the note is ever written over. A file that an earlier save left there is settled first
   (note_recovery.sats beside_settled), and so is every file of this save whose bytes may be nowhere else. *)

(* The new text is made under a name of its own, which says that it may be half a text, and gets the name
   it waits under in one step. The number is not the one os/files.sats write_file uses for the same note. *)
macdef NEW_TEXT_NUMBER = 1

(* The names tried for a file beside the note: each one more than the first is one that a file of an
   earlier save could not be moved from, or that waits there with a text only the unsaved copy has too. Such a
   file is not removed because the text at hand is the same: that has a BesideNew name still, and a program
   that ended now would leave a file that is removed when the vault is opened. *)
stadef PLACES_MAX = 16

macdef PLACES_MAX = 16

(* Whether the folder's file system gives a name only when it is free, in one step (os/files.sats
   rename_new): seen when the new text got its name. *)
datatype FreeNames =
    | FreeNamesTaken
    | FreeNamesUntold

(* The file the new text waits in, a C string. *)
datavtype Waiting =
    | WaitingAt of (Buf, FreeNames)
    | WaitingNowhere of ()

fun settled_free(settled: Settled): void =
    case+ settled of
    | ~SettledNothing() => ()
    | ~SettledAs(path) => buf_free(path)
    | ~SettledWaits() => ()
    | ~SettledStays() => ()

fun waiting_from{k:nat | k <= PLACES_MAX} .<PLACES_MAX-k>. (
    pf: !Ingress | path: string,
    made: string,
    number: int(k)
): Waiting =
    if number >= PLACES_MAX then
        WaitingNowhere()
    else let
        val place = path_beside(path, BesideStaged(), number)
    in
        case+ rename_new(made, buf_cstr(place)) of
        | ~EffectDone() => WaitingAt(place, FreeNamesTaken())
        | ~EffectFailed(_) =>
            if is_free(pf | buf_cstr(place)) then
                (* only this program makes such names, one of it at a time: a free one stays free *)
                case+ rename_path(made, buf_cstr(place)) of
                | ~EffectDone() => WaitingAt(place, FreeNamesUntold())
                | ~EffectFailed(_) => let
                        val () = buf_free(place)
                    in
                        WaitingNowhere()
                    end
            else let
                val () = settled_free(beside_settled(pf | buf_cstr(place), path, BesideStaged()))
                val () = buf_free(place)
            in
                waiting_from(pf | path, made, number + 1)
            end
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

(* What this save knows: the note, the file its new text waits in, the stamp of that text. *)
typedef Saving = @{
    path = string,
    staged = string,
    stamp = FileStamp
}

(* The staged text is not needed: the caller has it. *)
fun staged_dropped(saving: Saving, r: NoteReplaced): NoteReplaced = let
    val () = forget_copy(saving.staged)
in
    r
end

(* The new text is in the note. What came out of it is at place, another program's or not to be read: the
   note it became is told. It never gets the name of the note back, whose text is the new one: not even when
   the note was removed since. One that waits is told where it is: the unsaved copy goes with this save. *)
fun both_kept(pf: !Ingress | saving: Saving, place: string): NoteReplaced =
    case+ beside_settled(pf | place, saving.path, BesideStaged()) of
    | ~SettledNothing() => NoteReplaceDone(saving.stamp, 2)
    | ~SettledAs(kept) => NoteReplaceBoth(saving.stamp, 2, kept)
    | ~SettledWaits() => NoteReplaceBoth(saving.stamp, 2, need_path(place))
    | ~SettledStays() => NoteReplaceBoth(saving.stamp, 2, need_path(place))

(* The note is another program's, and the file at staged may be too. *)
fun foreign_kept(pf: !Ingress | saving: Saving): NoteReplaced = let
    val () = settled_free(beside_settled(pf | saving.staged, saving.path, BesideStaged()))
in
    NoteReplaceForeign()
end

(* The file at staged, of which the system did not tell whose it is: it goes when it holds our text. *)
fun untold_kept(pf: !Ingress | saving: Saving, text: !Buf): NoteReplaced =
    case+ file_holds(pf | saving.staged, text) of
    | HoldsThem() => staged_dropped(saving, NoteReplaceForeign())
    | HoldsOthers() => foreign_kept(pf | saving)
    | HoldsNone() => foreign_kept(pf | saving)

(* The other program's file found no way back from staged. The answer is what the note holds now. *)
fun not_put_back(pf: !Ingress | saving: Saving, text: !Buf): NoteReplaced =
    case+ file_is(saving.path, saving.stamp) of
    | FileIsOurs() => both_kept(pf | saving, saving.staged)
    | FileIsTheirs() => foreign_kept(pf | saving)
    | FileIsUnknown() =>
        case+ file_holds(pf | saving.path, text) of
        | HoldsThem() => both_kept(pf | saving, saving.staged)
        | HoldsOthers() => foreign_kept(pf | saving)
        | HoldsNone() => foreign_kept(pf | saving)

(* Another program's file is at staged and the text of this one, known by its stamp, at path. The two
   change places again. If a still newer file came out then, that one goes back: its program wrote
   over ours. A note that was removed meanwhile gets the other program's file, unless a new one
   is there. *)
fun put_back(pf: !Ingress | saving: Saving, text: !Buf): NoteReplaced =
    case+ swap_paths(saving.path, saving.staged) of
    | ~EffectDone() => (
            case+ file_is(saving.staged, saving.stamp) of
            | FileIsOurs() => staged_dropped(saving, NoteReplaceForeign())
            | FileIsTheirs() => let
                    (* whichever of the two is in the note then, the other is kept *)
                    val () = effect_free(swap_paths(saving.path, saving.staged))
                in
                    foreign_kept(pf | saving)
                end
            | FileIsUnknown() => untold_kept(pf | saving, text)
        )
    | ~EffectFailed(_) =>
        case+ rename_new(saving.staged, saving.path) of
        | ~EffectDone() => NoteReplaceForeign()
        | ~EffectFailed(_) => not_put_back(pf | saving, text)

(* ---- Without a change of places ---- *)

(* The staged text renamed over the note: where the file system has neither a change of places nor a step
   that takes a free name (no RENAME_EXCHANGE, no RENAME_NOREPLACE and no link), what another program writes
   between the comparison and this rename is lost. *)
fun staged_renamed(saving: Saving): NoteReplaced =
    case+ rename_path(saving.staged, saving.path) of
    | ~EffectDone() => NoteReplaceDone(saving.stamp, 1)
    | ~EffectFailed(e) => staged_dropped(saving, NoteReplaceFailed(e))

(* A name for what the note holds, where nothing is: one that an earlier save left there is settled. *)
fun taken_place{k:nat | k <= PLACES_MAX} .<PLACES_MAX-k>. (
    pf: !Ingress | path: string,
    number: int(k)
): Option_vt(Buf) =
    if number >= PLACES_MAX then
        None_vt()
    else let
        val place = path_beside(path, BesideOld(), number)
    in
        if is_free(pf | buf_cstr(place)) then
            Some_vt(place)
        else let
            val () = settled_free(beside_settled(pf | buf_cstr(place), path, BesideOld()))
            val () = buf_free(place)
        in
            taken_place(pf | path, number + 1)
        end
    end

(* The note is at place and the new text in the note: what came out is compared. *)
fun taken_compared(pf: !Ingress | saving: Saving, place: string, was: !Buf): NoteReplaced =
    case+ file_holds(pf | place, was) of
    | HoldsThem() => let
            val () = forget_copy(place)
        in
            NoteReplaceDone(saving.stamp, 2)
        end
    | HoldsOthers() => both_kept(pf | saving, place)
    | HoldsNone() => both_kept(pf | saving, place)

(* The note is at place and its name could not be had for the new text. A note that another program made
   meanwhile stays; else the one at place gets its name back. *)
fun taken_put_back(pf: !Ingress | saving: Saving, place: string): NoteReplaced = let
    val free = is_free(pf | saving.path)
    val () = settled_free(beside_settled(pf | place, saving.path, BesideOld()))
    val r = (
        if free then
            NoteReplaceFailed(IngressIoFailed())
        else
            NoteReplaceForeign()
    ): NoteReplaced
in
    staged_dropped(saving, r)
end

(* The note is taken away under a name of its own, whatever it holds at that moment, and the new text gets
   the note's name only when nothing has it. Between the two steps the note has no name: a program that ends
   there leaves it beside, and it gets its name back when the vault is opened (note_recovery.sats). *)
fun note_taken(pf: !Ingress | saving: Saving, was: !Buf): NoteReplaced =
    case+ taken_place(pf | saving.path, 0) of
    | ~None_vt() => staged_dropped(saving, NoteReplaceFailed(IngressIoFailed()))
    | ~Some_vt(place) => let
            val r = (
                case+ rename_path(saving.path, buf_cstr(place)) of
                | ~EffectFailed(e) =>
                    if is_free(pf | saving.path) then
                        staged_dropped(saving, NoteReplaceGone())
                    else
                        staged_dropped(saving, NoteReplaceFailed(e))
                | ~EffectDone() =>
                    case+ rename_new(saving.staged, saving.path) of
                    | ~EffectDone() => taken_compared(pf | saving, buf_cstr(place), was)
                    | ~EffectFailed(_) => taken_put_back(pf | saving, buf_cstr(place))
            ): NoteReplaced
            val () = buf_free(place)
        in
            r
        end

(* ---- A change of places that did not end ---- *)

(* Where a system without one step for it (Windows) keeps what the note held while the two files change
   places: the names of the first and of the second half (src/os_win/files_swap.dats). *)
macdef FIRST_HALF_NUMBER = 0
macdef SECOND_HALF_NUMBER = 500

(* The first file kept so, of the left names from number on; a C string. *)
fun kept_from{k,n:nat | n + k <= 1000} .<k>. (
    path: string,
    left: int(k),
    number: int(n)
): Option_vt(Buf) =
    if left = 0 then
        None_vt()
    else let
        val place = path_beside(path, BesideOld(), number)
    in
        if path_exists(buf_cstr(place)) then
            Some_vt(place)
        else let
            val () = buf_free(place)
        in
            kept_from(path, left - 1, number + 1)
        end
    end

fun kept_half(path: string): Option_vt(Buf) =
    case+ kept_from(path, PLACES_MAX, FIRST_HALF_NUMBER) of
    | ~Some_vt(place) => Some_vt(place)
    | ~None_vt() => kept_from(path, PLACES_MAX, SECOND_HALF_NUMBER)

(* The new text is in the note although the change of places failed: what came out is where the first half
   put it. *)
fun half_changed(pf: !Ingress | saving: Saving, was: !Buf): NoteReplaced =
    case+ kept_half(saving.path) of
    | ~None_vt() => NoteReplaceDone(saving.stamp, 2)
    | ~Some_vt(place) => let
            val r = taken_compared(pf | saving, buf_cstr(place), was)
            val () = buf_free(place)
        in
            r
        end

(* There is no note: the first half took it away, and it gets its name back, or another program removed it. *)
fun gone_or_kept(pf: !Ingress | saving: Saving): NoteReplaced =
    case+ kept_half(saving.path) of
    | ~None_vt() => staged_dropped(saving, NoteReplaceGone())
    | ~Some_vt(place) => let
            val () = settled_free(beside_settled(pf | buf_cstr(place), saving.path, BesideOld()))
            val () = buf_free(place)
        in
            staged_dropped(saving, NoteReplaceFailed(IngressIoFailed()))
        end

(* The note holds what was compared. A name that could not be had in one step before is asked for once more,
   for the new text itself: one call that failed is no file system without that step. *)
fun compared_over(pf: !Ingress | saving: Saving, names: FreeNames, was: !Buf): NoteReplaced =
    case+ names of
    | FreeNamesTaken() => note_taken(pf | saving, was)
    | FreeNamesUntold() => (
            case+ waiting_from(pf | saving.path, saving.staged, 1) of
            | ~WaitingNowhere() => staged_dropped(saving, NoteReplaceFailed(IngressIoFailed()))
            | ~WaitingAt(place, again) => let
                    val moved: Saving = @{
                        path = saving.path,
                        staged = buf_cstr(place),
                        stamp = saving.stamp
                    }
                    val r = (
                        case+ again of
                        | FreeNamesTaken() => note_taken(pf | moved, was)
                        | FreeNamesUntold() => staged_renamed(moved)
                    ): NoteReplaced
                    val () = buf_free(place)
                in
                    r
                end
        )

(* The two files did not change places: the note is as it was, or another program's by now. *)
fun not_changed(pf: !Ingress | saving: Saving, names: FreeNames, was: !Buf): NoteReplaced =
    case+ file_holds(pf | saving.path, was) of
    | HoldsNone() => gone_or_kept(pf | saving)
    | HoldsOthers() => (
            case+ file_is(saving.path, saving.stamp) of
            | FileIsOurs() => half_changed(pf | saving, was)
            | FileIsTheirs() => staged_dropped(saving, NoteReplaceForeign())
            | FileIsUnknown() => staged_dropped(saving, NoteReplaceForeign())
        )
    | HoldsThem() => compared_over(pf | saving, names, was)

(* ---- The replacement ---- *)

fun staged_over(
    pf: !Ingress | saving: Saving,
    names: FreeNames,
    was: !Buf,
    text: !Buf
): NoteReplaced =
    case+ swap_paths(saving.path, saving.staged) of
    | ~EffectDone() => (
            case+ file_holds(pf | saving.staged, was) of
            | HoldsThem() => staged_dropped(saving, NoteReplaceDone(saving.stamp, 2))
            | HoldsOthers() => put_back(pf | saving, text)
            | HoldsNone() => put_back(pf | saving, text)
        )
    | ~EffectFailed(_) => not_changed(pf | saving, names, was)

(* A note that is not there yet. *)
fun staged_new(pf: !Ingress | saving: Saving, names: FreeNames): NoteReplaced =
    case+ rename_new(saving.staged, saving.path) of
    | ~EffectDone() => NoteReplaceDone(saving.stamp, 1)
    | ~EffectFailed(e) =>
        if not(is_free(pf | saving.path)) then
            staged_dropped(saving, NoteReplaceForeign())
        else
            case+ names of
            | FreeNamesTaken() => staged_dropped(saving, NoteReplaceFailed(e))
            | FreeNamesUntold() => staged_renamed(saving)

fun staged_placed(
    pf: !Ingress | saving: Saving,
    names: FreeNames,
    was: !NoteWas,
    text: !Buf
): NoteReplaced =
    case+ was of
    | NoteWasBytes(b) => staged_over(pf | saving, names, b, text)
    | NoteWasAbsent() => staged_new(pf | saving, names)

(* The new text at made with the note's creation time, and its stamp. *)
fun text_made(pf: !Ingress | path: string, made: string, b: !Buf): Option_vt(FileStamp) =
    case+ ingress_write_file(pf | made, b) of
    | ~EffectDone() => let
            var seconds: llint = 0LL
            var nanoseconds: SubSecond = 0
            val () =
                if creation_of(path, seconds, nanoseconds) then
                    keep_creation(made, seconds, nanoseconds)
                else
                    ()
        in
            $FS.file_stamp(made)
        end
    | ~EffectFailed(_) => None_vt()

(* The text at made does not go on. *)
fun made_dropped(made: string): NoteReplaced = let
    val () = forget_copy(made)
in
    NoteReplaceFailed(IngressIoFailed())
end

(* The text at made, known by its stamp, takes the place of what the note held. *)
fun made_placed(
    pf: !Ingress | path: string,
    made: string,
    stamp: FileStamp,
    was: !NoteWas,
    text: !Buf
): NoteReplaced =
    case+ waiting_from(pf | path, made, 0) of
    | ~WaitingNowhere() => made_dropped(made)
    | ~WaitingAt(staged, names) => let
            val saving: Saving = @{path = path, staged = buf_cstr(staged), stamp = stamp}
            val r = staged_placed(pf | saving, names, was, text)
            val () = buf_free(staged)
        in
            r
        end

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
        | NoteReplaceBoth(_, _, kept) => let
                val () = log_info("DOC", "save_ok", path)
                val () = log_warn("DOC", "other_text_kept", buf_cstr(kept))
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

fun note_replace(pf: !Ingress | path: string, was: NoteWas, b: !Buf): NoteReplaced = let
    val r = (
        if cstr_is_empty(path) then
            NoteReplaceFailed(IngressMissing())
        else let
            val made = path_beside(path, BesideNew(), NEW_TEXT_NUMBER)
            val r = (
                case+ text_made(pf | path, buf_cstr(made), b) of
                | ~Some_vt(stamp) => made_placed(pf | path, buf_cstr(made), stamp, was, b)
                | ~None_vt() => made_dropped(buf_cstr(made))
            ): NoteReplaced
            val () = buf_free(made)
        in
            replace_told(path, r)
        end
    ): NoteReplaced
    val () = note_was_let_go(was)
in
    r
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

(* ---- A directory removed with everything below it (os/tree_removal.sats) ---------- *)

macdef REMOVE_TREE_BUDGET = 1073741824

(* Each directory holds an open handle while its tree is removed: the system's limit on them ends the
   descent, and the directory it could not open stays. *)
macdef REMOVE_TREE_DEPTH = TREE_DEPTH_MAX

fun listings_cut_told{n:nat} .<n>. (cuts: Listings(n)): void =
    case+ cuts of
    | ~ListingsWhole() => ()
    | ~ListingCut(e, more) => let
            val () = ingress_reject("remove_tree", e, "dir_listing_cut")
        in
            listings_cut_told(more)
        end

fun remove_tree(root: !Buf): Effected =
    case+ tree_remove(need_path_of(root), REMOVE_TREE_DEPTH, REMOVE_TREE_BUDGET) of
    | ~TreeWalked(gone, cuts) => let
            val () = listings_cut_told(cuts)
        in
            gone
        end
    | ~TreeTooLarge(cuts) => let
            val () = listings_cut_told(cuts)
            val () = println!(
                "event=ingress kind=remove_tree status=rejected reason=too_large fallback=partly_removed"
            )
        in
            EffectFailed(IngressTooLarge())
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
