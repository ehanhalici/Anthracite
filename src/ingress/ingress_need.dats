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
staload "os/fs.sats"
staload "os/cstr.sats"
staload "os/fs_buf.sats"
staload "os/diag.sats"
staload FS = "os/file_stamp.sats"
staload "os/vault_path.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
#include "ingress/ingress_door.hats"

(* Room of the path of a note's base, beside its virtual file (os/fs_buf.sats, vfs_path_of). *)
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

(* The stamp record of os/fs.sats (fs_file_stamp), which also says whether the file exists. *)
typedef DiskStamp = @{
    exists = bool,
    seconds = lint,
    nanoseconds = SubSecond,
    length = lint,
    device = ullint,
    inode = ullint
}

fun source_stamp_of(path: string): SourceStamp = let
    val vfs = vfs_path_of(path)
    val shadow = fs_file_stamp(buf_cstr(vfs))
    val active = shadow.exists andalso shadow.length > 0L
    val s = (if active then shadow else fs_file_stamp(path)): DiskStamp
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
    val vfs = vfs_path_of(path)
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
fun attribute_creation(path: string, seconds: &lint >> _, nanoseconds: &SubSecond >> _): bool =
    case+ kept_birth_time(path, seconds, nanoseconds) of
    | BirthKept() => true
    | BirthNotKept() => false
    | BirthNoTimeRecord() => let
            val () = ingress_reject("birth_time_attribute", IngressMalformed(), "birth_time")
        in
            false
        end

(* false when neither the attribute nor the file system knows when path was created. *)
fun creation_of(path: string, seconds: &lint >> _, nanoseconds: &SubSecond >> _): bool =
    if attribute_creation(path, seconds, nanoseconds) then
        true
    else
        birth_time(path, seconds, nanoseconds)

fun keep_creation(path: string, seconds: lint, nanoseconds: SubSecond): void =
    case+ keep_birth_time(path, seconds, nanoseconds) of
    | ~EffectDone() => ()
    | ~EffectFailed(e) => ingress_reject("birth_time_attribute", e, "creation_time_reset")

(* The base of a note's unsaved edits lives beside its unsaved copy. *)
fun base_path_of(path: string): Buf = let
    val vfs = vfs_path_of(path)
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
    val bp = base_path_of(path)
    val r = (
        if igt(buf_len(bp), 0) then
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
    val bp = base_path_of(path)
    val () =
        if igt(buf_len(bp), 0) then
            forget_copy(buf_cstr(bp))
        else
            ()
in
    buf_free(bp)
end

fun read_base(pf: !Ingress | path: string): FileRead = let
    val bp = base_path_of(path)
    val r = (
        if igt(buf_len(bp), 0) andalso path_exists(buf_cstr(bp)) then
            ingress_read_file(pf | buf_cstr(bp), INGRESS_NOTE_MAX_BYTES)
        else
            FileMissing()
    ): FileRead
    val () = buf_free(bp)
in
    r
end

(* The note save of the core's doc_save: the write and its DOC log line. *)
fun note_write(pf: !Ingress | path: string, b: !Buf): Effected =
    case+ ingress_write_file(pf | path, b) of
    | ~EffectDone() => let
            val () = log_info("DOC", "save_ok", path)
        in
            EffectDone()
        end
    | ~EffectFailed(e) => let
            val () = log_error("DOC", "save_failed", path)
        in
            EffectFailed(e)
        end

fun write_shadow(pf: !Ingress | path: string, b: !Buf): Effected =
    if cstr_is_empty(path) then
        EffectFailed(IngressMissing())
    else let
        val vfs = vfs_path_of(path)
        val vp = buf_cstr(vfs)
        val r = (
            if not(cstr_is_empty(vp)) then
                note_write(pf | vp, b)
            else
                EffectFailed(IngressMissing())
        ): Effected
        val () = buf_free(vfs)
    in
        r
    end

fun forget_shadow(path: string): void = let
    val vfs = vfs_path_of(path)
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
        var seconds: lint = 0L
        var nanoseconds: SubSecond = 0
        (* read before the write: afterwards path is another file *)
        val known = creation_of(path, seconds, nanoseconds)
    in
        case+ note_write(pf | path, b) of
        | ~EffectDone() => let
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

fun write_to(pf: !Ingress | to: WriteTo, path: string, b: !Buf): Effected =
    case+ to of
    | WriteFile() => ingress_write_file(pf | path, b)
    | WriteNoteShadow() => write_shadow(pf | path, b)
    | WriteNotePhysical() => write_physical(pf | path, b)
    | WriteNoteBase() => write_base(pf | path, b)

(* The tree copy of the file tree's duplicate (as it was in ui_tree): a directory is made,
   then each entry ("." and ".." skipped) is copied, a subdirectory (by its kind, or by a stat
   of it) with its tree; the copy stops, failed, at the first entry that fails. At most 16
   levels and COPY_TREE_ENTRIES entries per directory. *)
macdef COPY_TREE_DEPTH = 16
macdef COPY_TREE_ENTRIES = 65536
macdef COPY_TREE_NAME_BYTES = 256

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

(* The stack with one more directory open, or why it could not be opened (the stack below is
   closed then: the copy ends). *)
datavtype CopyOpen(int) =
    | {s:nat} CopyOpened(s) of (CopyStack(s))
    | {s:nat} CopyNotOpened(s) of (IngressError)

fun copy_not_opened{s:nat}(
    e: IngressError,
    src: Buf,
    dst: Buf,
    below: CopyStack(s)
): CopyOpen(s + 1) = let
    val () = buf_free(src)
    val () = buf_free(dst)
    val () = copy_stack_close(below)
in
    CopyNotOpened(e)
end

(* A directory at depth levels left: made at dst, opened at src. *)
fun copy_open{s:nat}(depth: Nat, src: Buf, dst: Buf, below: CopyStack(s)): CopyOpen(s + 1) =
    if depth <= 0 then
        copy_not_opened(IngressTooLarge(), src, dst, below)
    else
        case+ make_dir(buf_cstr(dst)) of
        | ~EffectFailed(e) => copy_not_opened(e, src, dst, below)
        | ~EffectDone() => let
                val dp = dir_open(buf_cstr(src))
            in
                if dp = the_null_ptr then
                    copy_not_opened(IngressIoFailed(), src, dst, below)
                else
                    CopyOpened(CopyStackCons(dp, src, dst, depth, COPY_TREE_ENTRIES, below))
            end

(* Whether the listing itself told that an entry is a directory. *)
datatype ToldKind =
    | ToldDir
    | NotTold

fun is_subdir(path: string, told: ToldKind): bool =
    path_is_dir(path)
        orelse (
            case+ told of
            | ToldDir() => true
            | NotTold() => false
        )

(* One entry of the innermost directory per step; the budget bounds the steps of one copy (a
   cut is logged and the copy fails). *)
fun copy_steps{b,s:nat} .<b,2>. (budget: Budget(b), st: CopyStack(s)): Effected =
    case+ st of
    | ~CopyStackNil() => EffectDone()
    | ~CopyStackCons(dp, src, dst, depth, rem, rest) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = println!(
                        "event=ingress kind=copy_tree status=rejected reason=too_large fallback=not_copied"
                    )
                in
                    copy_stack_close(CopyStackCons(dp, src, dst, depth, rem, rest));
                    EffectFailed(IngressTooLarge())
                end
            | BudgetLeft() =>
                if rem <= 0 then let
                    val () = dir_close(dp)
                    val () = buf_free(src)
                    val () = buf_free(dst)
                in
                    copy_steps(budget_spend(budget), rest)
                end else
                    copy_entry(budget, dp, src, dst, depth, rem, rest)
        )

(* The next entry of the innermost directory (dp, with a step and an entry left): the end of
   the directory, or an entry. *)
and copy_entry{b,s:nat | b > 0}{r:pos} .<b,1>. (
    budget: Budget(b),
    dp: ptr,
    src: Buf,
    dst: Buf,
    depth: Levels,
    rem: int(r),
    rest: CopyStack(s)
): Effected = let
    val room = bufn_make(COPY_TREE_NAME_BYTES)
    val entry = dir_next_entry(dp, room, 255)
    val name = buf_index_close(room)
in
    case+ entry of
    | DirNextEnd() => let
            val () = buf_free(name)
            val () = dir_close(dp)
            val () = buf_free(src)
            val () = buf_free(dst)
        in
            copy_steps(budget_spend(budget), rest)
        end
    | DirNextSub() =>
        copy_named(budget, name, ToldDir(), CopyStackCons(dp, src, dst, depth, rem - 1, rest))
    | DirNextFile() =>
        copy_named(budget, name, NotTold(), CopyStackCons(dp, src, dst, depth, rem - 1, rest))
    | DirNextUnknown() =>
        copy_named(budget, name, NotTold(), CopyStackCons(dp, src, dst, depth, rem - 1, rest))
end

(* The entry name of the innermost directory: a dot entry is passed over, a file copied, a
   subdirectory (told so by the listing, or by a stat) opened below it. *)
and copy_named{b,s:pos} .<b,0>. (
    budget: Budget(b),
    name: Buf,
    told: ToldKind,
    here: CopyStack(s)
): Effected = let
    val () = buf_trim_nul(name)
    val () = buf_terminate(name)
    val ns = buf_cstr(name)
in
    if ieq(c_strcmp(ns, "."), 0) orelse ieq(c_strcmp(ns, ".."), 0) then let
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
        if is_subdir(buf_cstr(c_src), told) then (
            case+ copy_open(below, c_src, c_dst, here) of
            | ~CopyOpened(st2) => copy_steps(budget_spend(budget), st2)
            | ~CopyNotOpened(e) => EffectFailed(e)
        ) else let
            val r = copy_file(buf_cstr(c_src), buf_cstr(c_dst))
            val () = buf_free(c_src)
            val () = buf_free(c_dst)
        in
            case+ r of
            | ~EffectDone() => copy_steps(budget_spend(budget), here)
            | ~EffectFailed(e) => let
                    val () = copy_stack_close(here)
                in
                    EffectFailed(e)
                end
        end
    end
end

macdef COPY_TREE_BUDGET = 16777216

fun copy_tree(depth: Nat, src: !Buf, dst: !Buf): Effected =
    case+ copy_open(depth, need_path_of(src), need_path_of(dst), CopyStackNil()) of
    | ~CopyOpened(st) => copy_steps(budget_make(COPY_TREE_BUDGET), st)
    | ~CopyNotOpened(e) => EffectFailed(e)

(* ---- A directory removed with everything below it ----------------------------------

   Each directory is listed and every entry ("." and ".." skipped) removed where the listing meets
   it: a subdirectory with its tree, anything else by its name, so a symbolic link goes and what it
   names stays. An entry that cannot be removed is passed over and the walk goes on; its directory
   is then not empty, so neither that directory nor any above it goes. The end of the root's own
   removal therefore tells of the whole tree: EffectDone means nothing of it is left. *)

(* The longest name a directory entry has (NAME_MAX, 255 bytes) with its NUL: a name is never cut,
   for a cut name would name another entry. *)
macdef REMOVE_TREE_NAME_BYTES = 256
macdef REMOVE_TREE_BUDGET = 1073741824

(* The open directories of the removal, innermost first: handle and path. *)
datavtype RemoveStack(int) =
    | RemoveStackNil(0) of ()
    | {s:nat} RemoveStackCons(s + 1) of (ptr, Buf, RemoveStack(s))

fun remove_stack_close{s:nat} .<s>. (st: RemoveStack(s)): void =
    case+ st of
    | ~RemoveStackNil() => ()
    | ~RemoveStackCons(dp, path, rest) => let
            val () = dir_close(dp)
            val () = buf_free(path)
        in
            remove_stack_close(rest)
        end

(* What the listing says an entry is. *)
datatype EntryKind =
    | EntryDir
    | EntryOther
    | EntryUntold

(* The directory at path open above the others; one that cannot be opened is removed at once when
   it is empty. *)
fun remove_open{s:pos}(path: Buf, below: RemoveStack(s)): [t:pos] RemoveStack(t) = let
    val dp = dir_open(buf_cstr(path))
in
    if dp = the_null_ptr then let
        (* a directory that stays keeps its parent: the root's removal tells *)
        val () = effect_free(remove_dir(buf_cstr(path)))
        val () = buf_free(path)
    in
        below
    end else
        RemoveStackCons(dp, path, below)
end

(* The entry at path of the innermost directory. unlink never removes a directory, so an entry of
   untold kind that is still there after it is a directory, unless it is a link: that is not
   entered. *)
fun remove_entry{s:pos}(path: Buf, kind: EntryKind, here: RemoveStack(s)): [t:pos] RemoveStack(t) =
    case+ kind of
    | EntryDir() => remove_open(path, here)
    | EntryOther() => let
            (* an entry that stays keeps its directory: the root's removal tells *)
            val () = effect_free(unlink_file(buf_cstr(path)))
            val () = buf_free(path)
        in
            here
        end
    | EntryUntold() => let
            val gone = effect_took(unlink_file(buf_cstr(path)))
        in
            if gone orelse path_is_link(buf_cstr(path)) then let
                val () = buf_free(path)
            in
                here
            end else
                remove_open(path, here)
        end

(* One entry of the innermost directory per step; the budget bounds the steps of one removal (a cut
   is logged and the removal fails). *)
fun remove_steps{b:nat}{s:pos} .<b,2>. (budget: Budget(b), st: RemoveStack(s)): Effected =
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
            val room = bufn_make(REMOVE_TREE_NAME_BYTES)
            val entry = dir_next_entry(dp, room, REMOVE_TREE_NAME_BYTES)
            prval () = fold@(st)
            val name = buf_index_close(room)
        in
            case+ entry of
            | DirNextEnd() => let
                    val () = buf_free(name)
                in
                    remove_listed(budget, st)
                end
            | DirNextSub() => remove_named(budget, name, EntryDir(), st)
            | DirNextFile() => remove_named(budget, name, EntryOther(), st)
            | DirNextUnknown() => remove_named(budget, name, EntryUntold(), st)
        end

(* The innermost directory, its entries all met: removed itself. *)
and remove_listed{b,s:pos} .<b,1>. (budget: Budget(b), st: RemoveStack(s)): Effected = let
    val+ ~RemoveStackCons(dp, path, rest) = st
    val () = dir_close(dp)
    val r = remove_dir(buf_cstr(path))
    val () = buf_free(path)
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
    if ieq(c_strcmp(ns, "."), 0) orelse ieq(c_strcmp(ns, ".."), 0) then let
        val () = buf_free(name)
    in
        remove_steps(budget_spend(budget), here)
    end else let
        val+ @RemoveStackCons(_, dir, _) = here
        val path = path_join(dir, name)
        prval () = fold@(here)
        val () = buf_free(name)
    in
        remove_steps(budget_spend(budget), remove_entry(path, kind, here))
    end
end

fun remove_tree(root: !Buf): Effected = let
    val path = need_path_of(root)
    val dp = dir_open(buf_cstr(path))
in
    if dp = the_null_ptr then let
        val r = remove_dir(buf_cstr(path))
        val () = buf_free(path)
    in
        r
    end else
        remove_steps(budget_make(REMOVE_TREE_BUDGET), RemoveStackCons(dp, path, RemoveStackNil()))
end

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

(* The entries of an open directory in order; left bounds the listing (a cut is logged). *)
fun list_entries{l,a:nat} .<l>. (
    pf: !Ingress | d: !IngressDir,
    left: int(l),
    acc: DirList(a)
): [m:nat] DirList(m) =
    if left = 0 then let
        val () = ingress_reject("dir", IngressTooLarge(), "dir_listing_cut")
    in
        list_reverse(acc, DirListNil())
    end else let
        var name = buf_make(INGRESS_NAME_MAX + 1)
        val entry = ingress_dir_next(pf | d, name)
    in
        case+ entry of
        | DirEnd() => let
                val () = buf_free(name)
            in
                list_reverse(acc, DirListNil())
            end
        | DirFile() => list_entries(pf | d, left - 1, DirListCons(name, KindFile(), acc))
        | DirSub() => list_entries(pf | d, left - 1, DirListCons(name, KindDir(), acc))
    end

fun dir_of(pf: !Ingress | path: string): DirRead =
    case+ ingress_dir_open(pf | path) of
    | ~None_vt() => DirMissing()
    | ~Some_vt(d) => let
            val xs = list_entries(pf | d, DIR_LIST_MAX_ENTRIES, DirListNil())
            val () = ingress_dir_close(pf | d)
        in
            DirListed(xs)
        end

(* The time of path as an ordering listing reports it; born is cleared when a creation time was
   asked and the file system has none (the modification time stands in for it). *)
fun modified_of(path: string): @(lint, SubSecond) = let
    val s = fs_file_stamp(path)
in
    @(s.seconds, s.nanoseconds)
end

fun born_of(path: string, born: &bool >> _): @(lint, SubSecond) = let
    var seconds: lint = 0L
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

fun stamp_of(dir: !Buf, name: !Buf, kind: StampKind, born: &bool >> _): @(lint, SubSecond) =
    case+ kind of
    | StampNone() => @(0L, 0)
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

fun stamped_reverse{x,y:nat} .<x>. (xs: StampedList(x), acc: StampedList(y)): StampedRead =
    case+ xs of
    | ~StampedNil() => StampedListed(acc)
    | ~StampedCons(name, kind, s, ns, rest) =>
        stamped_reverse(rest, StampedCons(name, kind, s, ns, acc))

(* The listing with each entry's time, in the order the system listed it. *)
fun stamp_entries{l,a:nat} .<l>. (
    dir: !Buf,
    xs: DirList(l),
    kind: StampKind,
    born: &bool >> _,
    acc: StampedList(a)
): StampedRead =
    case+ xs of
    | ~DirListNil() => stamped_reverse(acc, StampedNil())
    | ~DirListCons(name, fkind, rest) => let
            val t = stamp_of(dir, name, kind, born)
        in
            stamp_entries(dir, rest, kind, born, StampedCons(name, fkind, t.0, t.1, acc))
        end

fun stamped_dir_of(pf: !Ingress | path: !Buf, kind: StampKind): StampedRead =
    case+ dir_of(pf | buf_cstr(path)) of
    | ~DirMissing() => StampedMissing()
    | ~DirListed(xs) => let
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

fun resolve_of(vault: !Buf, rel: !Buf): Buf = let
    var dst = buf_make(64)
    val () = vault_resolve(vault, rel, dst)
in
    dst
end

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
            val vfs = vfs_path_of(path)
            val r = source_read(buf_cstr(vfs), limit)
            val () = buf_free(vfs)
        in
            r
        end
    | SourceAuto() => let
            val vfs = vfs_path_of(path)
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
    | ~NeedOp(fop) => AnswerOp(run_op(pf | fop))
    | ~NeedPause(us) => let
            val () = ingress_pause(pf | us)
        in
            AnswerPause()
        end
    | ~NeedResolve(v, r) => let
            val dst = resolve_of(v, r)
            val () = buf_free(v)
            val () = buf_free(r)
        in
            AnswerResolve(dst)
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
