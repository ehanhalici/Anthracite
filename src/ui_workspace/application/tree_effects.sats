(* The shell side of the file tree's requests (ui_workspace/tree/ui_tree.sats): each one is
   answered through the door and handed back to the tree. The tree decides what to list,
   create, rename, delete or copy; these functions only run its requests. *)
staload "mem.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"

(* The tree rows of path at depth (ui_tree.sats: tree_scan_start), and whether they are all of them. *)
fun app_tree_scan(
    pf: !Ingress | path: !Buf,
    depth: [d:nat | d <= 6] int(d),
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &TreeRows >> _,
    sort: TreeSort
): TreeCover
(* A new note or folder named name in dir (nothing for an empty name; a failure is reported).
   true when out_path now names it, or something that was already there and is left as it is. *)
fun app_do_create(pf: !Ingress | dir: !Buf, name: !Buf, isdir: bool, out_path: &Buf >> Buf): bool
(* true when old was renamed to out_new. *)
fun app_do_rename_resolved(pf: !Ingress | old: !Buf, name: !Buf, out_new: &Buf >> Buf): bool
(* true when src was copied to out_path (its free "<stem> <k><ext>" name). *)
fun app_do_duplicate(pf: !Ingress | src: !Buf, is_dir: bool, out_path: &Buf >> Buf): bool
(* true when target, strictly inside the vault, is gone. *)
fun app_do_delete_in_vault(pf: !Ingress | vault: !Buf, target: !Buf, is_dir: bool): bool
(* true when src is now dst; a failure is reported. *)
fun app_do_move(pf: !Ingress | src: !Buf, dst: !Buf): bool
(* The directory at path is made when there is none; a failure is reported. *)
fun ensure_dir_report(pf: !Ingress | path: string): void
