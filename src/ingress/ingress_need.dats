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

(* Room of a virtual-file path (os fs_vfs_path), as the core's readers sized it. *)
macdef VFS_PATH_BYTES = 512
(* A directory listing stops after this many entries; the cut is logged (dir_listing_cut).
   It is far above every reader's own limit, so no reader sees a cut listing. *)
macdef DIR_LIST_MAX_ENTRIES = 1048576

fun head_of{k:int}(path: string, count: int(k)): FileRead =
    case+ text_file_read_head(path, count) of
    | ~TextFile(b) => FileBytes(b)
    | ~TextFileError(code) =>
        if ine(fs_exists(path), 1) then
            FileMissing()
        else
            FileRejected(IngressIoFailed())

(* The virtual file of path into vfs: empty when the path is. *)
fun vfs_of(path: string, vfs: !Buf): string = let
    val () = fs_vfs_buf(path, vfs, VFS_PATH_BYTES - 1)
in
    buf_cstr(vfs)
end

(* The stamp record of os/fs.sats (fs_file_stamp), which also says whether the file exists. *)
typedef DiskStamp = @{
    exists = bool,
    seconds = lint,
    nanoseconds = int,
    length = lint,
    device = ullint,
    inode = ullint
}

fun source_stamp_of(path: string): SourceStamp = let
    val vfs = buf_make(VFS_PATH_BYTES)
    val shadow = fs_file_stamp(vfs_of(path, vfs))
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
    val vfs = buf_make(VFS_PATH_BYTES)
    val vp = vfs_of(path, vfs)
    val shadow = igt(strlen_sz(vp), 0) andalso ieq(fs_exists(vp), 1)
    val () = buf_free(vfs)
in
    shadow
end

(* The state of a note on disk, its image kind not asked. *)
fun note_state_plain(path: string): NoteState = let
    val shadow = has_shadow(path)
in
    @{exists = ieq(fs_exists(path), 1), shadow = shadow, image = false}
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
    @{exists = ieq(fs_exists(path), 1), shadow = shadow, image = image}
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
fun attribute_creation(path: string, seconds: &lint >> _, nanoseconds: &int >> _): bool = let
    val found = fs_birth_attr_get(path, seconds, nanoseconds)
    val () =
        if ilt(found, 0) then
            ingress_reject("birth_time_attribute", IngressMalformed(), "birth_time")
        else
            ()
in
    igt(found, 0)
end

(* false when neither the attribute nor the file system knows when path was created. *)
fun creation_of(path: string, seconds: &lint >> _, nanoseconds: &int >> _): bool =
    if attribute_creation(path, seconds, nanoseconds) then
        true
    else
        igt(fs_birth_raw(path, seconds, nanoseconds), 0)

fun keep_creation(path: string, seconds: lint, nanoseconds: int): void =
    if ine(fs_birth_attr_set(path, seconds, nanoseconds), 0) then
        ingress_reject("birth_time_attribute", IngressIoFailed(), "creation_time_reset")
    else
        ()

(* The base of a note's unsaved edits lives beside its unsaved copy. *)
fun base_path_of(path: string): Buf = let
    val vfs = buf_make(VFS_PATH_BYTES)
    val vp = vfs_of(path, vfs)
    var out: Buf = buf_make(VFS_PATH_BYTES)
    val () = buf_push_cstr(out, vp)
    val () =
        if igt(strlen_sz(vp), 0) then
            buf_push_cstr_range(out, ".base", 0, 5)
        else
            ()
    val () = buf_terminate(out)
    val () = buf_free(vfs)
in
    out
end

fun write_base(path: string, b: !Buf): bool = let
    val bp = base_path_of(path)
    val ok = (
        if igt(buf_len(bp), 0) then
            ieq(fs_write_buf(buf_cstr(bp), b, buf_len(b)), 1)
        else
            false
    ): bool
    val () = buf_free(bp)
in
    ok
end

fun forget_base(path: string): void = let
    val bp = base_path_of(path)
    val () =
        if not(igt(buf_len(bp), 0) andalso ieq(fs_exists(buf_cstr(bp)), 1)) then
            ()
        else if ine(fs_unlink(buf_cstr(bp)), 0) then
            report_failure("vfs_unlink", buf_cstr(bp))
        else
            ()
in
    buf_free(bp)
end

fun read_base(pf: !Ingress | path: string): FileRead = let
    val bp = base_path_of(path)
    val r = (
        if igt(buf_len(bp), 0) andalso ieq(fs_exists(buf_cstr(bp)), 1) then
            ingress_read_file(pf | buf_cstr(bp), INGRESS_NOTE_MAX_BYTES)
        else
            FileMissing()
    ): FileRead
    val () = buf_free(bp)
in
    r
end

(* The note save of the core's doc_save: the write and its DOC log line. *)
fun note_write(path: string, b: !Buf): bool = let
    val ok = ieq(fs_write_buf(path, b, buf_len(b)), 1)
    val () =
        if ok then
            log_info("DOC", "save_ok", path)
        else
            log_error("DOC", "save_failed", path)
in
    ok
end

fun write_shadow(path: string, b: !Buf): bool =
    if ile(strlen_sz(path), 0) then
        false
    else let
        val vfs = buf_make(VFS_PATH_BYTES)
        val vp = vfs_of(path, vfs)
        val ok = (
            if igt(strlen_sz(vp), 0) then
                note_write(vp, b)
            else
                false
        ): bool
        val () = buf_free(vfs)
    in
        ok
    end

(* The note itself, then its unsaved copy is removed (a failed removal is reported). *)
fun write_physical(path: string, b: !Buf): bool =
    if ile(strlen_sz(path), 0) then
        false
    else let
        var seconds: lint = 0L
        var nanoseconds: int = 0
        (* read before the write: afterwards path is another file *)
        val known = creation_of(path, seconds, nanoseconds)
        val ok = note_write(path, b)
        val () =
            if ok andalso known then
                keep_creation(path, seconds, nanoseconds)
            else
                ()
        val vfs = buf_make(VFS_PATH_BYTES)
        val vp = vfs_of(path, vfs)
        val ul = (
            if igt(strlen_sz(vp), 0) andalso ieq(fs_exists(vp), 1) then
                fs_unlink(vp)
            else
                0
        ): int
        val () =
            if ine(ul, 0) then
                report_failure("vfs_unlink", vp)
            else
                ()
        val () = buf_free(vfs)
        val () = if ok then forget_base(path) else ()
    in
        ok
    end

fun write_to(pf: !Ingress | to: WriteTo, path: string, b: !Buf): bool =
    case+ to of
    | WriteFile() => ingress_write_file(pf | path, b, buf_len(b))
    | WriteNoteShadow() => write_shadow(path, b)
    | WriteNotePhysical() => write_physical(path, b)
    | WriteNoteBase() => write_base(path, b)

(* The tree copy of the file tree's duplicate (as it was in ui_tree): a directory is made,
   then each entry ("." and ".." skipped) is copied, a subdirectory (by its kind, or by a stat
   of it) with its tree; the copy stops, false, at the first entry that fails. At most 16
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

(* A directory at depth levels left: made at dst, opened at src. *)
fun copy_open{s:nat}(
    depth: Nat,
    src: Buf,
    dst: Buf,
    below: CopyStack(s)
): Option_vt(CopyStack(s + 1)) =
    if depth <= 0 then let
        val () = buf_free(src)
        val () = buf_free(dst)
        val () = copy_stack_close(below)
    in
        None_vt()
    end else if ine(fs_mkdir(buf_cstr(dst)), 0) then let
        val () = buf_free(src)
        val () = buf_free(dst)
        val () = copy_stack_close(below)
    in
        None_vt()
    end else let
        val dp = dir_open(buf_cstr(src))
    in
        if dp = the_null_ptr then let
            val () = buf_free(src)
            val () = buf_free(dst)
            val () = copy_stack_close(below)
        in
            None_vt()
        end else
            Some_vt(CopyStackCons(dp, src, dst, depth, COPY_TREE_ENTRIES, below))
    end

(* One entry of the innermost directory per step; the budget bounds the steps of one copy (a
   cut is logged and the copy fails). *)
fun copy_steps{b,s:nat} .<b,1>. (budget: Budget(b), st: CopyStack(s)): bool =
    case+ st of
    | ~CopyStackNil() => true
    | ~CopyStackCons(dp, src, dst, depth, rem, rest) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = println!(
                        "event=ingress kind=copy_tree status=rejected reason=too_large fallback=not_copied"
                    )
                in
                    copy_stack_close(CopyStackCons(dp, src, dst, depth, rem, rest));
                    false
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
   the directory, a dot entry, a file copied or a subdirectory opened below it. *)
and copy_entry{b,s:nat | b > 0}{r:pos} .<b,0>. (
    budget: Budget(b),
    dp: ptr,
    src: Buf,
    dst: Buf,
    depth: Levels,
    rem: int(r),
    rest: CopyStack(s)
): bool = let
    var name = buf_make(COPY_TREE_NAME_BYTES)
    var isdir: int = 0
    val has_next = dir_next_buf(dp, name, 255, isdir)
in
    if ieq(has_next, 0) then let
        val () = buf_free(name)
        val () = dir_close(dp)
        val () = buf_free(src)
        val () = buf_free(dst)
    in
        copy_steps(budget_spend(budget), rest)
    end else let
        val () = buf_trim_nul(name)
        val () = buf_terminate(name)
        val ns = buf_cstr(name)
    in
        if ieq(c_strcmp(ns, "."), 0) orelse ieq(c_strcmp(ns, ".."), 0) then let
            val () = buf_free(name)
        in
            copy_steps(budget_spend(budget), CopyStackCons(dp, src, dst, depth, rem - 1, rest))
        end else let
            val c_src = path_join(src, name)
            val c_dst = path_join(dst, name)
            val () = buf_free(name)
            val is_d = ieq(fs_isdir(buf_cstr(c_src)), 1) orelse ieq(isdir, 1)
            val here = CopyStackCons(dp, src, dst, depth, rem - 1, rest)
        in
            if is_d then (
                case+ copy_open(depth - 1, c_src, c_dst, here) of
                | ~Some_vt(st2) => copy_steps(budget_spend(budget), st2)
                | ~None_vt() => false
            ) else let
                val ok = ieq(fs_copy_file(buf_cstr(c_src), buf_cstr(c_dst)), 0)
                val () = buf_free(c_src)
                val () = buf_free(c_dst)
            in
                if ok then
                    copy_steps(budget_spend(budget), here)
                else let
                    val () = copy_stack_close(here)
                in
                    false
                end
            end
        end
    end
end

macdef COPY_TREE_BUDGET = 16777216

fun copy_tree(depth: Nat, src: !Buf, dst: !Buf): bool =
    case+ copy_open(depth, need_path_of(src), need_path_of(dst), CopyStackNil()) of
    | ~Some_vt(st) => copy_steps(budget_make(COPY_TREE_BUDGET), st)
    | ~None_vt() => false

fun run_op(pf: !Ingress | fop: FsOp): bool =
    case+ fop of
    | ~FsMkdir(p) => let
            val ok = ingress_mkdir(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            ok
        end
    | ~FsCreateEmpty(p) => let
            val ok = ieq(fs_atomic_write(buf_cstr(p), the_null_ptr, 0), 1)
            val () = buf_free(p)
        in
            ok
        end
    | ~FsRename(a, b) => let
            val ok = ingress_rename(pf | buf_cstr(a), buf_cstr(b))
            val () = buf_free(a)
            val () = buf_free(b)
        in
            ok
        end
    | ~FsUnlink(p) => let
            val ok = ingress_unlink(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            ok
        end
    | ~FsRmdir(p) => let
            val ok = ingress_rmdir(pf | buf_cstr(p))
            val () = buf_free(p)
        in
            ok
        end
    | ~FsRemoveTree(p) => let
            val () = fs_remove_tree(buf_cstr(p))
            val () = buf_free(p)
        in
            true
        end
    | ~FsCopyFile(a, b) => let
            val ok = ieq(fs_copy_file(buf_cstr(a), buf_cstr(b)), 0)
            val () = buf_free(a)
            val () = buf_free(b)
        in
            ok
        end
    | ~FsCopyTree(a, b) => let
            val ok = copy_tree(COPY_TREE_DEPTH, a, b)
            val () = buf_free(a)
            val () = buf_free(b)
        in
            ok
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
fun modified_of(path: string): @(lint, int) = let
    val s = fs_file_stamp(path)
in
    @(s.seconds, s.nanoseconds)
end

fun born_of(path: string, born: &bool >> _): @(lint, int) = let
    var seconds: lint = 0L
    var nanoseconds: int = 0
in
    if creation_of(path, seconds, nanoseconds) then
        @(seconds, nanoseconds)
    else let
        val () = born := false
    in
        modified_of(path)
    end
end

fun stamp_of(dir: !Buf, name: !Buf, kind: StampKind, born: &bool >> _): @(lint, int) =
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
    if igt(fs_size(effective), limit) then
        FileRejected(IngressTooLarge())
    else
        case+ text_file_read(effective) of
        | ~TextFile(b) => FileBytes(b)
        | ~TextFileError(code) =>
            if ine(fs_exists(effective), 1) then
                FileMissing()
            else
                FileRejected(IngressIoFailed())

fun source_file_of{l:int}(path: string, limit: int(l), which: SourceWhich): FileRead =
    case+ which of
    | SourceNote() => source_read(path, limit)
    | SourceShadow() => let
            val vfs = buf_make(VFS_PATH_BYTES)
            val r = source_read(vfs_of(path, vfs), limit)
            val () = buf_free(vfs)
        in
            r
        end
    | SourceAuto() => let
            val vfs = buf_make(VFS_PATH_BYTES)
            val vp = vfs_of(path, vfs)
            val r = source_read((if igt(fs_size(vp), 0) then vp else path), limit)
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
            val ok = write_to(pf | to, buf_cstr(p), b)
            val () = buf_free(p)
            val () = buf_free(b)
        in
            AnswerWrite(ok)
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
