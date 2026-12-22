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
   with more than MAX_TREE_ENTRIES entries is cut (TreeScanCut: the shell logs it). *)

(* Whether the rows are all there is (below MAX_TREE_DEPTH nothing is listed, whole or not). TreeCut:
   entries may be missing, with the first reason met: a directory that could not be opened or read to
   its end (the door's reason), or more entries or rows than the limits (IngressTooLarge). *)
datavtype TreeCover =
    | TreeWhole of ()
    | TreeCut of IngressError

(* The cover of a listing cut now; one already cut keeps its reason. *)
fun tree_cover_cut(cover: &TreeCover >> _, e: IngressError):<1> void
fun tree_cover_free(cover: TreeCover):<1> void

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
stadef TREE_ROWS_MAX = 4000
typedef TreeRows = [r:nat | r <= TREE_ROWS_MAX] int(r)
(* A row of the tree table, ~1 for none. *)
typedef TreeSource = [r:int | ~1 <= r; r < TREE_ROWS_MAX] int(r)

(* The walk so far, the directory (its depth and path) whose listing was asked for, and the number
   of rows there are (the walk is the only writer of the row count while it runs). *)
datavtype TreeWalk =
    {s,m:nat} TreeWalkOf of (TreeFrames(s, m), [d:nat | d <= 6] int(d), Buf, TreeSort, TreeRows)

(* The walk left after a listing was cut: its frames and its sort. *)
datavtype TreeRest =
    {s,m:nat} TreeRestOf of (TreeFrames(s, m), TreeSort)

(* TreeScanCut: the listing of the directory at the path held more than MAX_TREE_ENTRIES entries
   and the rest was dropped; the walk goes on (tree_scan_continue) once the cut is logged. *)
datavtype TreeScan =
    | TreeScanDone of ()
    | TreeScanAsk of (Need(nk_stamped), TreeWalk)
    | TreeScanCut of (Buf, TreeRest)

(* The listing of path at depth; n rows are already there (nothing is listed past the limit). cover
   is cut at the step that leaves something out. *)
fun tree_scan_start(
    path: !Buf,
    depth: [d:nat | d <= 6] int(d),
    n: TreeRows,
    sort: TreeSort,
    cover: &TreeCover >> _
):<1> TreeScan
fun tree_scan_resume(
    w: TreeWalk,
    a: Answer(nk_stamped),
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &TreeRows >> _,
    cover: &TreeCover >> _
):<1> TreeScan
fun tree_walk_free(w: TreeWalk):<1> void
fun tree_scan_continue(
    r: TreeRest,
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &TreeRows >> _,
    cover: &TreeCover >> _
):<1> TreeScan
fun tree_rest_free(r: TreeRest):<1> void

(* ---- Changes --------------------------------------------------------------------

   A change is a request and, should it fail, what is reported (report_failure(event, path)). *)
datavtype TreeOp =
    | TreeOpNone of ()
    | TreeOpAsk of (Need(nk_op), Buf, string)

(* A new note (name.md unless the name has a dot) or folder in dir; none for an empty name. *)
fun tree_create_op(dir: !Buf, name: !Buf, isdir: Toggle):<1> TreeOp
fun tree_create_note_op(dir: !Buf, name: !Buf):<1> TreeOp
fun tree_create_dir_op(dir: !Buf, name: !Buf):<1> TreeOp
(* Creating never replaces what is already there: when the stat of the target finds
   something, the change is dropped (the shell logs it) and the caller opens what exists. *)
fun tree_create_taken(a: Answer(nk_stat)):<1> bool

(* Renaming old to name (trimmed) in the same directory, keeping .md on a note: first the
   kind of old is asked (a directory never gets .md), none for an empty, "." / ".." or
   slashed name; then the rename, none when the name is unchanged. out_new is the new path. *)
fun tree_rename_plan(old: !Buf, name: !Buf, out_new: &Buf >> Buf):<1> Option_vt(Need(nk_stat))
fun tree_rename_stat(old: !Buf, name: !Buf, out_new: &Buf >> Buf, a: Answer(nk_stat)):<1> TreeOp

(* Deleting target strictly inside the vault (never the vault, never a path with a ".."
   segment): none outside it. Its kind is asked; a directory (or is_dir) is removed with its
   tree, a file is unlinked (reported when it fails); nothing happens to a missing target.
   It is deleted when a last stat finds nothing there. *)
fun tree_delete_in_vault_plan(vault: !Buf, target: !Buf):<1> Option_vt(Need(nk_stat))

datavtype TreeDelete =
    | TreeDeleteMissing of ()
    | TreeDeleteAsk of (TreeOp)

fun tree_delete_in_vault_stat(target: !Buf, is_dir: bool, a: Answer(nk_stat)):<1> TreeDelete
fun tree_delete_gone(a: Answer(nk_stat)):<1> bool

(* Duplicating src as "<stem> <k><ext>" beside it, k the first of 1..1000 whose path is free:
   each candidate's stat is asked in turn, then the copy (a directory with its tree). *)
datavtype DupProbe =
    {r,i:nat | r + i == 1000} DupProbeOf of (int(r), Buf, Buf, Buf, int(i), bool)

datavtype DupStep =
    | DupNone of ()
    | DupAsk of (Need(nk_stat), DupProbe)
    | DupCopy of (Need(nk_op))

fun tree_dup_plan(src: !Buf, is_dir: bool, out_path: &Buf >> Buf):<1> DupStep
fun tree_dup_probe(src: !Buf, k: DupProbe, a: Answer(nk_stat), out_path: &Buf >> Buf):<1> DupStep
