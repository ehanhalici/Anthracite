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
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/tree/ui_tree_order.sats"
staload "foundation/arith.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict): a row
   count is at most MAX_TREE_ITEMS, a depth at most 6, a length a size. *)
#include "foundation/arith_strict.hats"

(* Row k of the meta table (4 words): the table is grown to hold it first, so the four stores
   are proven. *)
fn tree_row_store{k:nat | k < 4000}(
    meta: &Buf >> _,
    k: int(k),
    depth: TreeDepth,
    isdir: DirMark,
    text_off: Sz,
    path_len: Sz
):<1> void = let
    val () = buf_index_var(meta)
    val () = bufn_reserve(meta, 16 * k + 16)
    val () = bufn_set32(meta, 4 * k, depth)
    val () = bufn_set32(meta, 4 * k + 1, dir_mark_int(isdir))
    val () = bufn_set32(meta, 4 * k + 2, text_off)
    val () = bufn_set32(meta, 4 * k + 3, path_len)
    val () = buf_unindex_var(meta)
in
end

(* Row k of the walk: its meta row and its path, and the count one higher. *)
fn tree_add{k:nat | k < 4000}(
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &TreeRows >> _,
    k: int(k),
    depth: TreeDepth,
    isdir: DirMark,
    path: !Buf
):<1> void = let
    val () = tree_row_store(meta, k, depth, isdir, buf_len(text), buf_len(path))
    val () = buffer_append_all(text, path)
in
    n := k + 1
end

(* The walk is bounded by static metrics: the frames on the stack (each a directory at depth
   d <= MAX_TREE_DEPTH (6)) and the entries left in the top frame's listing; a listing read
   past MAX_TREE_ENTRIES entries is truncated (TreeScanCut, logged by the shell). The rows
   are capped by MAX_TREE_ITEMS. *)
macdef MAX_TREE_ENTRIES = 1000000

implement tree_cover_free(cover) =
    case+ cover of
    | ~TreeWhole() => ()
    | ~TreeCut(_) => ()

implement tree_cover_cut(cover, e) =
    case+ cover of
    | TreeCut(_) => ()
    | ~TreeWhole() => cover := TreeCut(e)

fun frames_free{s,m:nat} .<s>. (fs: TreeFrames(s, m)):<1> void =
    case+ fs of
    | ~TreeFramesNil() => ()
    | ~TreeFramesCons(d, path, xs, left, rest) => let
            val () = buf_free(path)
            val () = stamped_list_free(xs)
        in
            frames_free(rest)
        end

implement tree_rest_free(r) = let
    val+ ~TreeRestOf(fs, _) = r
in
    frames_free(fs)
end

implement tree_walk_free(w) = let
    val+ ~TreeWalkOf(fs, d, path, _, _) = w
    val () = buf_free(path)
in
    frames_free(fs)
end

(* A directory entry is a directory row, anything else a file row. *)
fn mark_of_kind(kind: FileKind):<> DirMark =
    case+ kind of
    | KindDir() => DirYes()
    | KindFile() => DirNo()

(* One step of the walk: the next entry of the top frame (its row, then its listing when it
   is a directory to descend into), or the frame done. *)
fun advance{s,m:nat} .<s,m>. (
    fs: TreeFrames(s, m),
    sort: TreeSort,
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &TreeRows >> _,
    cover: &TreeCover >> _
):<1> TreeScan =
    case+ fs of
    | ~TreeFramesNil() => TreeScanDone()
    | ~TreeFramesCons(d, path, xs, left, rest) =>
        if left = 0 then let
            val () = stamped_list_free(xs)
            val () = tree_cover_cut(cover, IngressTooLarge())
        in
            TreeScanCut(path, TreeRestOf(rest, sort))
        end else
            case+ xs of
            | ~StampedNil() => let
                    val () = buf_free(path)
                in
                    advance(rest, sort, meta, text, n, cover)
                end
            | ~StampedCons(name, kind, _, _, more) => let
                    val skip = scan_skip(name)
                    val child = join2(path, name)
                    val () = buf_free(name)
                    val here = TreeFramesCons(d, path, more, left - 1, rest)
                    val k = n
                in
                    if skip then let
                        val () = buf_free(child)
                    in
                        advance(here, sort, meta, text, n, cover)
                    end else if k < MAX_TREE_ITEMS then let
                        val () = tree_add(meta, text, n, k, d, mark_of_kind(kind), child)
                        val k2 = n
                    in
                        case+ kind of
                        | KindDir() =>
                            if k2 < MAX_TREE_ITEMS then (
                                if d < 6 then
                                    TreeScanAsk(
                                        NeedStampedDir(need_path_of(child), tree_sort_stamp(sort)),
                                        TreeWalkOf(here, d + 1, child, sort, k2)
                                    )
                                else let
                                    val () = buf_free(child)
                                in
                                    advance(here, sort, meta, text, n, cover)
                                end
                            ) else let
                                val () = buf_free(child)
                                val () = tree_cover_cut(cover, IngressTooLarge())
                            in
                                advance(here, sort, meta, text, n, cover)
                            end
                        | KindFile() => let
                                val () = buf_free(child)
                            in
                                advance(here, sort, meta, text, n, cover)
                            end
                    end else let
                        val () = buf_free(child)
                        val () = tree_cover_cut(cover, IngressTooLarge())
                    in
                        advance(here, sort, meta, text, n, cover)
                    end
                end

implement tree_scan_continue(r, meta, text, n, cover) = let
    val+ ~TreeRestOf(fs, sort) = r
in
    advance(fs, sort, meta, text, n, cover)
end

(* A table already holding MAX_TREE_ITEMS rows lists nothing. *)
implement tree_scan_start(path, depth, n, sort, cover) =
    if n >= MAX_TREE_ITEMS then let
        val () = tree_cover_cut(cover, IngressTooLarge())
    in
        TreeScanDone()
    end else
        (* the walk keeps its own copy of path *)
        TreeScanAsk(
            NeedStampedDir(need_path_of(path), tree_sort_stamp(sort)),
            TreeWalkOf(TreeFramesNil(), depth, need_path_of(path), sort, n)
        )

(* A directory that cannot be opened lists nothing. The walk holds the row count; the caller's
   count follows it. *)
implement tree_scan_resume(w, a, meta, text, n, cover) = let
    val+ ~TreeWalkOf(fs, d, path, sort, rows) = w
    var count: TreeRows = rows
    val step = (
        case+ answer_stamped_dir(a) of
        | ~StampedListed(xs) => advance(
                TreeFramesCons(d, path, tree_order_entries(xs, sort), MAX_TREE_ENTRIES, fs),
                sort,
                meta,
                text,
                count,
                cover
            )
        | ~StampedCut(xs, e) => let
                val () = tree_cover_cut(cover, e)
            in
                advance(
                    TreeFramesCons(d, path, tree_order_entries(xs, sort), MAX_TREE_ENTRIES, fs),
                    sort,
                    meta,
                    text,
                    count,
                    cover
                )
            end
        | ~StampedMissing() => let
                val () = buf_free(path)
            in
                advance(fs, sort, meta, text, count, cover)
            end
        | ~StampedRefused(e) => let
                (* the door logged why; its row stays, with nothing below it *)
                val () = buf_free(path)
                val () = tree_cover_cut(cover, e)
            in
                advance(fs, sort, meta, text, count, cover)
            end
    ): TreeScan
    val () = n := count
in
    step
end

implement tree_create_note_op(dir, name) =
    if buf_len(name) <= 0 then
        TreeOpNone()
    else let
        var path: Buf = buf_make(DO_CREATE_PATH_INITIAL_BYTES)
        val () = child_path(dir, name, path)
        val has_dot = has_dot_char_at(name, 0)
        val () = buffer_append_string_if(path, toggle_of(not(has_dot)), ".md")
    in
        TreeOpAsk(NeedOp(FsCreateEmpty(need_path_of(path))), path, "create_file")
    end

implement tree_create_dir_op(dir, name) =
    if buf_len(name) <= 0 then
        TreeOpNone()
    else let
        var path: Buf = buf_make(DO_CREATE_PATH_INITIAL_BYTES)
        val () = child_path(dir, name, path)
    in
        TreeOpAsk(NeedOp(FsMkdir(need_path_of(path))), path, "create_dir")
    end

implement tree_create_op(dir, name, isdir) =
    case+ isdir of
    | On() => tree_create_dir_op(dir, name)
    | Off() => tree_create_note_op(dir, name)

implement tree_create_taken(a) = let
    val r = answer_stat(a)
    val taken = stat_exists(r)
    val () = stat_read_free(r)
in
    taken
end

fn rn_trim_left{n:nat}(b: !Buf, n: int(n)):<> [k:nat | k <= n] int(k) = let
    val r = buf_skip_either(b, 0, n, 32, 9)
in
    if r >= 0 then r else n
end

fn rn_trim_right{st,n:nat | st <= n; n <= SZ_MAX}(
    b: !Buf,
    st: int(st),
    n: int(n)
):<> [k:nat | k <= n] int(k) = let
    val r = buf_rskip_either(b, st, n, 32, 9)
in
    if r >= 0 then r + 1 else st
end

fn rn_has_slash{en:nat}(b: !Buf, en: int(en)):<> bool = buf_find_byte(b, 0, en, 47) >= 0

fn rename_target(old: !Buf, trimmed: !Buf, out_new: &Buf >> Buf, old_is_dir: bool):<1> TreeOp = let
    var dir = buf_make(DO_RENAME_DIR_INITIAL_BYTES)
    val () = dirname_of(old, dir)
    val () = child_path(dir, trimmed, out_new)
    val old_is_md = not(old_is_dir) andalso ends_ci(old, ".md")
    val need_md = old_is_md andalso not(ends_ci(trimmed, ".md"))
    val () = buffer_append_string_if(out_new, toggle_of(need_md), ".md")
    val () = buf_free(dir)
in
    if cstr_same(buffer_c_string(old), buffer_c_string(out_new)) then
        TreeOpNone()
    else
        TreeOpAsk(
            NeedOp(FsRename(need_path_of(old), need_path_of(out_new))),
            need_path_of(old),
            "tree_rename"
        )
end

fn rn_valid(trimmed: !Buf):<1> bool = let
    val tlen = buf_len(trimmed)
    val ts = buffer_c_string(trimmed)
in
    not(cstr_same(ts, ".") orelse cstr_same(ts, "..") orelse rn_has_slash(trimmed, tlen))
end

(* The name given back, or released when it is no usable file name. *)
fn rn_usable(trimmed: Buf):<1> Option_vt(Buf) =
    if rn_valid(trimmed) then
        Some_vt(trimmed)
    else let
        val () = buf_free(trimmed)
    in
        None_vt()
    end

(* The name trimmed of blanks, when it is a usable file name. *)
fn rn_trimmed(name: !Buf):<1> Option_vt(Buf) = let
    val n = buf_len(name)
    val st = rn_trim_left(name, n)
    val en = rn_trim_right(name, st, n)
in
    if st >= en then
        None_vt()
    else let
        var trimmed = buf_make(DO_RENAME_PATH_INITIAL_BYTES)
    in
        case+ buffer_append_sized(trimmed, name, st, en - st) of
        | RangeCopied() => rn_usable(trimmed)
        | RangeOutside() => let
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

fn last_dot{n:nat}(b: !Buf, n: int(n)):<> [k:int | ~1 <= k] int(k) = buf_rfind_byte(b, 1, n, 46)

fn split_stem_ext(name: !Buf, is_dir: bool, stem: &Buf >> Buf, ext: &Buf >> Buf):<1> void = let
    val n = buf_len(name)
    val dot = (
        if is_dir orelse n <= 1 then
            ~1
        else
            last_dot(name, n)
    ): [k:int | ~1 <= k] int(k)
    val () = buffer_clear(stem)
    val () = buffer_clear(ext)
    val () = buffer_append_all(stem, name)
in
    if dot > 0 then (
        buf_truncate(stem, dot);
        buffer_append_rest(ext, name, dot)
    ) else
        ()
end

fn make_dup_candidate(
    dir: !Buf,
    stem: !Buf,
    ext: !Buf,
    n: natLte(1000),
    dst: &Buf >> Buf
):<1> void = let
    val () = buffer_clear(dst)
    val dlen = buf_len(dir)
    val () = buffer_append_all(dst, dir)
    val () =
        if dlen > 0 then (
            if buf_byte_is(dir, dlen - 1, 47) then
                ()
            else
                buffer_push_byte(dst, 47)
        ) else
            ()
    val () = buffer_append_all(dst, stem)
    val () = buffer_push_byte(dst, 32)
    val () = buffer_append_integer(dst, n)
in
    buffer_append_all(dst, ext)
end

(* A candidate path: probe it, or give up after 1000. rem candidates are left, the next is idx. *)
fn dup_next{rem,idx:nat | rem + idx == 1001}(
    rem: int(rem),
    dir: Buf,
    stem: Buf,
    ext: Buf,
    idx: int(idx),
    is_dir: bool,
    out: &Buf >> Buf
):<1> DupStep =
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
    if slen <= 0 then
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
        if buf_len(dir) > 0 then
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
        dup_next(rem, dir, stem, ext, idx + 1, is_dir, out_path)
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

(* Whether a segment ".." starts at or after i, rem bytes left up to en (i + rem = en). *)
fun has_dotdot_segment_m{i,en,rem:nat | i + rem == en; en <= SZ_MAX} .<rem>. (
    b: !Buf,
    i: int(i),
    en: int(en),
    at_seg_start: bool,
    rem: int(rem)
):<1> bool =
    if rem = 0 then
        false
    else let
        val c = buf_peek(b, i)
    in
        if at_seg_start
            andalso c = 46
            andalso i + 1 < en
            andalso buf_byte_is(b, i + 1, 46)
            andalso (i + 2 = en orelse buf_byte_is(b, i + 2, 47))
        then
            true
        else
            has_dotdot_segment_m(b, i + 1, en, c = 47, rem - 1)
    end

(* The vault length without one trailing slash. *)
fn vault_len_no_slash(vault: !Buf):<> Sz = let
    val vlen0 = buf_len(vault)
in
    if vlen0 <= 1 then
        vlen0
    else if buf_byte_is(vault, vlen0 - 1, 47) then
        vlen0 - 1
    else
        vlen0
end

(* The target must be longer than vault + '/', so the segment walk below has tlen - (vlen + 1) > 0 bytes. *)
fn path_strictly_inside_vault(vault: !Buf, target: !Buf):<1> bool = let
    val vlen = vault_len_no_slash(vault)
    val tlen = buf_len(target)
in
    if vlen <= 0 then
        false
    else if tlen > vlen + 1 then
        (buf_byte_is(target, vlen, 47)
            andalso buf_range_eq(target, 0, vault, 0, vlen)
            andalso not(has_dotdot_segment_m(target, vlen + 1, tlen, true, tlen - (vlen + 1))))
    else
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
