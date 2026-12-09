#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "effect/need.sats"
staload "flag.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/application/tree_effects.sats"

(* Every listing the walk asks for adds a row first (its directory's), so a listing beyond
   MAX_TREE_ITEMS + 1 cannot be asked; the fuel only bounds the loop for the checker. *)
macdef TREE_SCAN_FUEL = 4002

fun scan_run{f:nat} .<f>. (
    pf: !Ingress | fuel: int(f),
    step: TreeScan,
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &int >> _
): void =
    case+ step of
    | ~TreeScanDone() => ()
    | ~TreeScanAsk(need, w) =>
        if fuel = 0 then let
            val () = need_free(need)
            val () = tree_walk_free(w)
            val () = println!(
                "event=tree_scan status=rejected reason=more_listings_than_rows fallback=listing_cut"
            )
        in
            ()
        end else
            scan_run(
                pf | fuel - 1,
                tree_scan_resume(w, ingress_answer(pf | need), meta, text, n),
                meta,
                text,
                n
            )

implement app_tree_scan(pf | path, depth, meta, text, n, sort) =
    scan_run(pf | TREE_SCAN_FUEL, tree_scan_start(path, depth, n, sort), meta, text, n)

fun op_run(pf: !Ingress | t: TreeOp): bool =
    case+ t of
    | ~TreeOpNone() => false
    | ~TreeOpAsk(need, path, event) => tree_op_done(path, event, ingress_answer(pf | need))

implement app_do_create(pf | dir, name, isdir, out_path) = let
    val () = buffer_clear(out_path)
in
    case+ tree_create_op(dir, name, toggle_of(isdir)) of
    | ~TreeOpNone() => false
    | ~TreeOpAsk(need, path, event) => let
            val () = buffer_append_all(out_path, path)
            val taken = tree_create_taken(path, ingress_answer(pf | NeedStat(need_path_of(path))))
        in
            if taken then let
                val () = need_free(need)
                val () = buf_free(path)
            in
                true
            end else
                tree_op_done(path, event, ingress_answer(pf | need))
        end
end

implement app_do_rename_resolved(pf | old, name, out_new) =
    case+ tree_rename_plan(old, name, out_new) of
    | ~None_vt() => false
    | ~Some_vt(need) => op_run(pf | tree_rename_stat(old, name, out_new, ingress_answer(pf | need)))

implement app_do_delete(pf | path) = let
    val done = op_run(pf | tree_delete_stat(path, ingress_answer(pf | tree_delete_plan(path))))
in
    if done then () else ()
end

(* At most 1000 candidates are probed (tree_dup_plan); the fuel bounds the loop for the checker. *)
macdef DUP_FUEL = 1001

fun dup_run{f:nat} .<f>. (
    pf: !Ingress | fuel: int(f),
    src: !Buf,
    step: DupStep,
    out_path: &Buf >> Buf
): bool =
    case+ step of
    | ~DupNone() => false
    | ~DupCopy(need) => answer_done(ingress_answer(pf | need))
    | ~DupAsk(need, k) =>
        if fuel = 0 then let
            val () = need_free(need)
            val+ ~DupProbeOf(rem, dir, stem, ext, idx, is_dir) = k
            val () = buf_free(dir)
            val () = buf_free(stem)
            val () = buf_free(ext)
            val () = println!(
                "event=tree_duplicate status=rejected reason=too_many_probes fallback=not_copied"
            )
        in
            false
        end else
            dup_run(
                pf | fuel - 1,
                src,
                tree_dup_probe(src, k, ingress_answer(pf | need), out_path),
                out_path
            )

implement app_do_duplicate(pf | src, is_dir, out_path) =
    dup_run(pf | DUP_FUEL, src, tree_dup_plan(src, is_dir, out_path), out_path)

implement app_do_delete_in_vault(pf | vault, target, is_dir) =
    case+ tree_delete_in_vault_plan(vault, target) of
    | ~None_vt() => false
    | ~Some_vt(need) => (
            case+ tree_delete_in_vault_stat(target, is_dir, ingress_answer(pf | need)) of
            | ~TreeDeleteMissing() => false
            | ~TreeDeleteAsk(t) => let
                    val done = op_run(pf | t)
                    val () = if done then () else ()
                in
                    tree_delete_gone(ingress_answer(pf | NeedStat(need_path_of(target))))
                end
        )
