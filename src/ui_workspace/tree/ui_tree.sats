staload "mem.sats"
staload "flag.sats"
staload "effect/need.sats"
staload "ui_workspace/common/ui_common.sats"

(* The file tree reads and changes nothing itself (Ingress phase 6): every listing, stat and
   file system change is a request (effect/need.sats) the shell answers through the door
   (ui_workspace/application/tree_effects.sats), and the tree resumes from the answer. *)

(* ---- Listing --------------------------------------------------------------------

   The tree is listed depth first, as rows (meta: depth, kind, text offset, path length;
   text: the paths): a directory's entries in the order of the sort (directories before
   files, ui_tree_order.sats), each
   subdirectory listed right after its row, down to MAX_TREE_DEPTH (6) levels and at most
   MAX_TREE_ITEMS rows; dot entries are skipped. Each directory is one NeedStampedDir; a directory
   with more than MAX_TREE_ENTRIES entries is cut (logged). *)
datavtype TreeFrames(int,int) =
    | TreeFramesNil(0, 0) of ()
    | {s,m,m2:nat} TreeFramesCons(s + 1, m) of (
          [d:nat | d <= 6] int(d),
          Buf,
          StampedList(m),
          [l:nat] int(l),
          TreeFrames(s, m2)
      )

(* The rows already in the tables: at most MAX_TREE_ITEMS (ui_common.sats; ui_tree.dats proves
   the two agree where it compares with it). *)
typedef TreeRows = [r:nat | r <= 4000] int(r)

(* The walk so far, the directory (its depth and path) whose listing was asked for, and the number
   of rows there are (the walk is the only writer of the row count while it runs). *)
datavtype TreeWalk =
    {s,m:nat} TreeWalkOf of (TreeFrames(s, m), [d:nat | d <= 6] int(d), Buf, TreeSort, TreeRows)

datavtype TreeScan =
    | TreeScanDone of ()
    | TreeScanAsk of (Need(nk_stamped), TreeWalk)

(* The listing of path at depth; n rows are already there (nothing is listed past the limit
   or outside depths 0..6; a negative n is rejected, logged, and lists nothing). *)
fun tree_scan_start(path: !Buf, depth: int, n: int, sort: TreeSort): TreeScan
fun tree_scan_resume(
    w: TreeWalk,
    a: Answer(nk_stamped),
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &int >> _
): TreeScan
fun tree_walk_free(w: TreeWalk): void

(* ---- Changes --------------------------------------------------------------------

   A change is a request and, should it fail, what is reported (report_failure(event, path)). *)
datavtype TreeOp =
    | TreeOpNone of ()
    | TreeOpAsk of (Need(nk_op), Buf, string)

(* Whether the change took effect; a failure is reported here. *)
fun tree_op_done(path: Buf, event: string, a: Answer(nk_op)): bool

(* A new note (name.md unless the name has a dot) or folder in dir; none for an empty name. *)
fun tree_create_op(dir: !Buf, name: !Buf, isdir: Toggle): TreeOp
fun tree_create_note_op(dir: !Buf, name: !Buf): TreeOp
fun tree_create_dir_op(dir: !Buf, name: !Buf): TreeOp
(* Creating never replaces what is already there: when the stat of the target finds
   something, the change is dropped (logged) and the caller opens what exists. *)
fun tree_create_taken(path: !Buf, a: Answer(nk_stat)): bool

(* Renaming old to name (trimmed) in the same directory, keeping .md on a note: first the
   kind of old is asked (a directory never gets .md), none for an empty, "." / ".." or
   slashed name; then the rename, none when the name is unchanged. out_new is the new path. *)
fun tree_rename_plan(old: !Buf, name: !Buf, out_new: &Buf >> Buf): Option_vt(Need(nk_stat))
fun tree_rename_stat(old: !Buf, name: !Buf, out_new: &Buf >> Buf, a: Answer(nk_stat)): TreeOp

(* Deleting path: its kind is asked first (a directory is removed with rmdir). *)
fun tree_delete_plan(path: !Buf): Need(nk_stat)
fun tree_delete_stat(path: !Buf, a: Answer(nk_stat)): TreeOp

(* Deleting target strictly inside the vault (never the vault, never a path with a ".."
   segment): none outside it. Its kind is asked; a directory (or is_dir) is removed with its
   tree, a file is unlinked (reported when it fails); nothing happens to a missing target.
   It is deleted when a last stat finds nothing there. *)
fun tree_delete_in_vault_plan(vault: !Buf, target: !Buf): Option_vt(Need(nk_stat))

datavtype TreeDelete =
    | TreeDeleteMissing of ()
    | TreeDeleteAsk of (TreeOp)

fun tree_delete_in_vault_stat(target: !Buf, is_dir: bool, a: Answer(nk_stat)): TreeDelete
fun tree_delete_gone(a: Answer(nk_stat)): bool

(* Duplicating src as "<stem> <k><ext>" beside it, k the first of 1..1000 whose path is free:
   each candidate's stat is asked in turn, then the copy (a directory with its tree). *)
datavtype DupProbe =
    {r,i:nat | r + i == 1000} DupProbeOf of (int(r), Buf, Buf, Buf, int(i), bool)

datavtype DupStep =
    | DupNone of ()
    | DupAsk of (Need(nk_stat), DupProbe)
    | DupCopy of (Need(nk_op))

fun tree_dup_plan(src: !Buf, is_dir: bool, out_path: &Buf >> Buf): DupStep
fun tree_dup_probe(src: !Buf, k: DupProbe, a: Answer(nk_stat), out_path: &Buf >> Buf): DupStep
