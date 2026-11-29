#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef SCAN_DIR_IMPL_NAME_INITIAL_BYTES = 256
macdef DO_CREATE_PATH_INITIAL_BYTES = 8
macdef DO_RENAME_DIR_INITIAL_BYTES = 8
macdef DO_RENAME_PATH_INITIAL_BYTES = 8

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/diag.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/tree/ui_tree_order.sats"

(* Row n of the meta table (4 words): the table is grown to hold it first, so the
   four stores are proven. A negative row index is rejected visibly: nothing is stored. *)
fun tree_row_store(
    meta: &Buf >> _,
    n: int,
    depth: int,
    isdir: DirMark,
    text_off: int,
    path_len: int
): bool = let
    val k = airlock_int(n)
in
    if k >= 0 then let
        val () = buf_index_var(meta)
        val () = bufn_reserve(meta, 16 * k + 16)
        val () = bufn_set32(meta, 4 * k, depth)
        val () = bufn_set32(meta, 4 * k + 1, dir_mark_int(isdir))
        val () = bufn_set32(meta, 4 * k + 2, text_off)
        val () = bufn_set32(meta, 4 * k + 3, path_len)
        val () = buf_unindex_var(meta)
    in
        true
    end else let
        val () = println!("event=tree_row_store status=rejected reason=negative_row row=", n)
    in
        false
    end
end

fun tree_add(
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &int >> _,
    depth: int,
    isdir: DirMark,
    path: !Buf
): void = let
    val stored = tree_row_store(meta, n, depth, isdir, buf_len(text), buf_len(path))
in
    if stored then let
        val () = buffer_append_range(text, path, 0, buf_len(path))
    in
        n := iadd(n, 1)
    end else
        ()
end

fun tree_add_if(
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &int >> _,
    depth: int,
    isdir: DirMark,
    path: !Buf,
    go: Toggle
): void =
    if is_on(go) then
        tree_add(meta, text, n, depth, isdir, path)
    else let
        val () = buffer_preserve(meta)
        val () = buffer_preserve(text)
    in
        ()
    end

(* The walk is bounded by static metrics: the frames on the stack (each a directory at depth
   d <= MAX_TREE_DEPTH (6)) and the entries left in the top frame's listing; a listing read
   past MAX_TREE_ENTRIES entries is truncated, which is logged ("ui_tree" warning). The rows
   are capped by MAX_TREE_ITEMS. *)
macdef MAX_TREE_ENTRIES = 1000000

fun tree_entries_exhausted(path: !Buf): void =
    log_warn(
        "ui_tree",
        "directory has more entries than MAX_TREE_ENTRIES; listing truncated",
        buffer_c_string(path)
    )

fun frames_free{s,m:nat} .<s>. (fs: TreeFrames(s, m)): void =
    case+ fs of
    | ~TreeFramesNil() => ()
    | ~TreeFramesCons(d, path, xs, left, rest) => let
            val () = buf_free(path)
            val () = stamped_list_free(xs)
        in
            frames_free(rest)
        end

implement tree_walk_free(w) = let
    val+ ~TreeWalkOf(fs, d, path, _) = w
    val () = buf_free(path)
in
    frames_free(fs)
end

(* One step of the walk: the next entry of the top frame (its row, then its listing when it
   is a directory to descend into), or the frame done. *)
fun advance{s,m:nat} .<s,m>. (
    fs: TreeFrames(s, m),
    sort: TreeSort,
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &int >> _
): TreeScan =
    case+ fs of
    | ~TreeFramesNil() => TreeScanDone()
    | ~TreeFramesCons(d, path, xs, left, rest) =>
        if left = 0 then let
            val () = tree_entries_exhausted(path)
            val () = buf_free(path)
            val () = stamped_list_free(xs)
        in
            advance(rest, sort, meta, text, n)
        end else (
            case+ xs of
            | ~StampedNil() => let
                    val () = buf_free(path)
                in
                    advance(rest, sort, meta, text, n)
                end
            | ~StampedCons(name, kind, _, _, more) => let
                    val skip = scan_skip(name)
                    val child = join2(path, name)
                    val () = buf_free(name)
                    val isd = (
                        if skip then
                            DirNo()
                        else (
                            case+ kind of
                              KindDir() => DirYes()
                            | KindFile() => DirNo()
                        )
                    ): DirMark
                    val goadd = not(skip) andalso ilt(n, MAX_TREE_ITEMS)
                    val () = tree_add_if(meta, text, n, d, isd, child, toggle_of(goadd))
                    val godir =
                        not(skip) andalso is_dir_mark(isd, DirYes) andalso ilt(n, MAX_TREE_ITEMS)
                    val here = TreeFramesCons(d, path, more, left - 1, rest)
                in
                    if godir then (
                        if d < 6 then
                            TreeScanAsk(
                                NeedStampedDir(need_path_of(child), tree_sort_stamp(sort)),
                                TreeWalkOf(here, d + 1, child, sort)
                            )
                        else let
                            val () = buf_free(child)
                        in
                            advance(here, sort, meta, text, n)
                        end
                    ) else let
                        val () = buf_free(child)
                    in
                        advance(here, sort, meta, text, n)
                    end
                end
        )

(* A depth above MAX_TREE_DEPTH (or below 0) lists nothing. *)
implement tree_scan_start(path, depth, n, sort) = let
    val d = airlock_int(depth)
in
    if d >= 0 then (
        if d <= 6 then (
            if ige(n, MAX_TREE_ITEMS) then
                TreeScanDone()
            else
                TreeScanAsk(
                    NeedStampedDir(need_path_of(path), tree_sort_stamp(sort)),
                    TreeWalkOf(TreeFramesNil(), d, need_path_of(path), sort)
                )
        ) else
            TreeScanDone()
    ) else
        TreeScanDone()
end

(* A directory that cannot be opened lists nothing. *)
implement tree_scan_resume(w, a, meta, text, n) = let
    val+ ~TreeWalkOf(fs, d, path, sort) = w
in
    case+ answer_stamped_dir(a) of
    | ~StampedListed(xs) => advance(
            TreeFramesCons(d, path, tree_order_entries(xs, sort), MAX_TREE_ENTRIES, fs),
            sort,
            meta,
            text,
            n
        )
    | ~StampedMissing() => let
            val () = buf_free(path)
        in
            advance(fs, sort, meta, text, n)
        end
end

implement tree_op_done(path, event, a) = let
    val ok = answer_done(a)
    val () =
        if ok then
            ()
        else
            report_failure(event, buffer_c_string(path))
    val () = buf_free(path)
in
    ok
end

implement tree_create_op(dir, name, isdir) = let
    val nlen = buf_len(name)
in
    if nlen <= 0 then
        TreeOpNone()
    else let
        var path: Buf = buf_make(DO_CREATE_PATH_INITIAL_BYTES)
        val () = child_path(dir, name, path)
        val has_dot = has_dot_char(name, 0)
        val need_md = not(isdir) andalso not(has_dot)
        val () = buffer_append_string_if(path, toggle_of(need_md), ".md")
        val op_need = (
            if isdir then
                NeedOp(FsMkdir(need_path_of(path)))
            else
                NeedOp(FsCreateEmpty(need_path_of(path)))
        ): Need(nk_op)
    in
        TreeOpAsk(op_need, path, (if isdir then "create_dir" else "create_file"))
    end
end

implement tree_create_taken(path, a) = let
    val r = answer_stat(a)
    val taken = stat_exists(r)
    val () = stat_read_free(r)
    val () =
        if taken then
            println!(
                "event=tree_create status=rejected reason=exists fallback=open_existing path=",
                buffer_c_string(path)
            )
        else
            ()
in
    taken
end

fun rn_is_ws(b: int): bool = ieq(b, 32) orelse ieq(b, 9)

fun rn_trim_left(b: !Buf, n: int): int = let
    val r = buf_skip_either(b, 0, airlock_int(n), 32, 9)
in
    if ige(r, 0) then r else n
end

fun rn_trim_right(b: !Buf, st: int, n: int): int = let
    val r = buf_rskip_either(b, airlock_int(st), airlock_int(n), 32, 9)
in
    if ige(r, 0) then iadd(r, 1) else st
end

fun rn_has_slash(b: !Buf, en: int): bool = ige(buf_find_byte(b, 0, airlock_int(en), 47), 0)

fun rename_target(old: !Buf, trimmed: !Buf, out_new: &Buf >> Buf, old_is_dir: bool): TreeOp = let
    var dir = buf_make(DO_RENAME_DIR_INITIAL_BYTES)
    val () = dirname_of(old, dir)
    val () = child_path(dir, trimmed, out_new)
    val old_is_md = not(old_is_dir) andalso ends_ci(old, ".md")
    val need_md = old_is_md andalso not(ends_ci(trimmed, ".md"))
    val () = buffer_append_string_if(out_new, toggle_of(need_md), ".md")
    val () = buf_free(dir)
in
    if ieq(c_strcmp(buffer_c_string(old), buffer_c_string(out_new)), 0) then
        TreeOpNone()
    else
        TreeOpAsk(
            NeedOp(FsRename(need_path_of(old), need_path_of(out_new))),
            need_path_of(old),
            "tree_rename"
        )
end

fun rn_valid(trimmed: !Buf): bool = let
    val tlen = buf_len(trimmed)
    val ts = buffer_c_string(trimmed)
in
    not(ieq(c_strcmp(ts, "."), 0)
        orelse ieq(c_strcmp(ts, ".."), 0)
        orelse rn_has_slash(trimmed, tlen))
end

(* The name trimmed of blanks, when it is a usable file name. *)
fun rn_trimmed(name: !Buf): Option_vt(Buf) = let
    val n = buf_len(name)
    val st = rn_trim_left(name, n)
    val en = rn_trim_right(name, st, n)
in
    if ige(st, en) then
        None_vt()
    else let
        var trimmed = buf_make(DO_RENAME_PATH_INITIAL_BYTES)
        val () = buffer_append_range(trimmed, name, st, en)
    in
        if rn_valid(trimmed) then
            Some_vt(trimmed)
        else let
            val () = buf_free(trimmed)
        in
            None_vt()
        end
    end
end

implement tree_rename_plan(old, name, out_new) = let
    val () = buffer_clear(out_new)
in
    case+ rn_trimmed(name) of
    | ~None_vt() => None_vt()
    | ~Some_vt(t) => let
            val () = buf_free(t)
        in
            Some_vt(NeedStat(need_path_of(old)))
        end
end

implement tree_rename_stat(old, name, out_new, a) = let
    val r = answer_stat(a)
    val old_is_dir = stat_is_dir(r)
    val () = stat_read_free(r)
in
    case+ rn_trimmed(name) of
    | ~None_vt() => TreeOpNone()
    | ~Some_vt(t) => let
            val op_ = rename_target(old, t, out_new, old_is_dir)
            val () = buf_free(t)
        in
            op_
        end
end

implement tree_delete_plan(path) = NeedStat(need_path_of(path))

implement tree_delete_stat(path, a) = let
    val r = answer_stat(a)
    val is_dir = stat_is_dir(r)
    val () = stat_read_free(r)
    val op_need = (
        if is_dir then
            NeedOp(FsRmdir(need_path_of(path)))
        else
            NeedOp(FsUnlink(need_path_of(path)))
    ): Need(nk_op)
in
    TreeOpAsk(op_need, need_path_of(path), "tree_delete")
end

fun last_dot(b: !Buf, n: int): int = buf_rfind_byte(b, 1, airlock_int(n), 46)

fun split_stem_ext(name: !Buf, is_dir: bool, stem: &Buf >> Buf, ext: &Buf >> Buf): void = let
    val n = buf_len(name)
    val dot =
        if is_dir orelse ile(n, 1) then
            ~1
        else
            last_dot(name, n)
    val () = buffer_clear(stem)
    val () = buffer_clear(ext)
in
    if igt(dot, 0) then (
        buffer_append_range(stem, name, 0, dot);
        buffer_append_range(ext, name, dot, n)
    ) else
        buffer_append_range(stem, name, 0, n)
end

fun make_dup_candidate(dir: !Buf, stem: !Buf, ext: !Buf, n: int, dst: &Buf >> Buf): void = let
    val () = buffer_clear(dst)
    val dlen = buf_len(dir)
    val () = buffer_append_all(dst, dir)
    val () =
        if igt(dlen, 0) andalso not(buf_byte_is(dir, isub(dlen, 1), 47)) then
            buffer_push_byte(dst, 47)
        else
            ()
    val () = buffer_append_all(dst, stem)
    val () = buffer_push_byte(dst, 32)
    val () = buffer_append_integer(dst, n)
in
    buffer_append_all(dst, ext)
end

(* A candidate path: probe it, or give up after 1000. *)
fun dup_next{rem:nat}(
    rem: int(rem),
    dir: Buf,
    stem: Buf,
    ext: Buf,
    idx: int,
    is_dir: bool,
    out: &Buf >> Buf
): DupStep =
    if rem = 0 then let
        val () = buf_free(dir)
        val () = buf_free(stem)
        val () = buf_free(ext)
    in
        DupNone()
    end else let
        val () = make_dup_candidate(dir, stem, ext, idx, out)
    in
        DupAsk(NeedStat(need_path_of(out)), DupProbeOf(rem - 1, dir, stem, ext, idx, is_dir))
    end

implement tree_dup_plan(src_path, is_dir, out_path) = let
    val () = buffer_clear(out_path)
    val slen = buf_len(src_path)
in
    if ile(slen, 0) then
        DupNone()
    else let
        var dir = buf_make(64)
        var name = buf_make(64)
        var stem = buf_make(64)
        var ext = buf_make(16)
        val () = dirname_of(src_path, dir)
        val () = base_name(src_path, name)
        val () = split_stem_ext(name, is_dir, stem, ext)
        val () = buf_free(name)
    in
        if igt(buf_len(dir), 0) then
            dup_next(1000, dir, stem, ext, 1, is_dir, out_path)
        else let
            val () = buf_free(dir)
            val () = buf_free(stem)
            val () = buf_free(ext)
        in
            DupNone()
        end
    end
end

(* A free candidate is copied to (a directory with its tree, MAX_DIR_ENTRIES entries per
   directory, 16 levels); a taken one moves on to the next. *)
implement tree_dup_probe(src_path, k, a, out_path) = let
    val+ ~DupProbeOf(rem, dir, stem, ext, idx, is_dir) = k
    val r = answer_stat(a)
    val taken = stat_exists(r)
    val () = stat_read_free(r)
in
    if taken then
        dup_next(rem, dir, stem, ext, iadd(idx, 1), is_dir, out_path)
    else let
        val () = buf_free(dir)
        val () = buf_free(stem)
        val () = buf_free(ext)
    in
        if is_dir then
            DupCopy(NeedOp(FsCopyTree(need_path_of(src_path), need_path_of(out_path))))
        else
            DupCopy(NeedOp(FsCopyFile(need_path_of(src_path), need_path_of(out_path))))
    end
end

fun has_dotdot_segment_m{rem:nat} .<rem>. (
    b: !Buf,
    i: int,
    en: int,
    at_seg_start: bool,
    rem: int(rem)
): bool =
    if rem = 0 then
        false
    else if ige(i, en) then
        false
    else let
        val c = buf_peek(b, i)
    in
        if at_seg_start
            andalso ieq(c, 46)
            andalso ilt(iadd(i, 1), en)
            andalso buf_byte_is(b, iadd(i, 1), 46)
            andalso (ieq(iadd(i, 2), en) orelse buf_byte_is(b, iadd(i, 2), 47))
        then
            true
        else
            has_dotdot_segment_m(b, iadd(i, 1), en, ieq(c, 47), rem - 1)
    end

(* The vault length without one trailing slash. *)
fun vault_len_no_slash(vault: !Buf): [v:int] int(v) = let
    val vlen0 = airlock_int(buf_len(vault))
in
    if vlen0 > 1 then (
        if buf_byte_is(vault, vlen0 - 1, 47) then
            vlen0 - 1
        else
            vlen0
    ) else
        vlen0
end

(* The target must be longer than vault + '/', so the segment walk below has tlen - (vlen + 1) > 0 bytes. *)
fun path_strictly_inside_vault(vault: !Buf, target: !Buf): bool = let
    val vlen = vault_len_no_slash(vault)
    val tlen = airlock_int(buf_len(target))
in
    if vlen > 0 then (
        if tlen > vlen + 1 then
            (buf_byte_is(target, vlen, 47)
                andalso buf_range_eq(target, 0, vault, 0, vlen)
                andalso not(has_dotdot_segment_m(target, vlen + 1, tlen, true, tlen - (vlen + 1))))
        else
            false
    ) else
        false
end

implement tree_delete_in_vault_plan(vault, target) =
    if not(path_strictly_inside_vault(vault, target)) then
        None_vt()
    else
        Some_vt(NeedStat(need_path_of(target)))

implement tree_delete_in_vault_stat(target, is_dir, a) = let
    val r = answer_stat(a)
    val present = stat_exists(r)
    val dir = stat_is_dir(r)
    val () = stat_read_free(r)
in
    if not(present) then
        TreeDeleteMissing()
    else if is_dir orelse dir then
        TreeDeleteAsk(TreeOpAsk(
            NeedOp(FsRemoveTree(need_path_of(target))),
            need_path_of(target),
            "tree_delete"
        ))
    else
        TreeDeleteAsk(TreeOpAsk(
            NeedOp(FsUnlink(need_path_of(target))),
            need_path_of(target),
            "tree_delete"
        ))
end

implement tree_delete_gone(a) = let
    val r = answer_stat(a)
    val gone = not(stat_exists(r))
    val () = stat_read_free(r)
in
    gone
end
