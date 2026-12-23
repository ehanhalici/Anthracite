#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "effect/need.sats"
staload "flag.sats"
staload "ingress/ingress.sats"
staload "os/diag.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/application/tree_effects.sats"

(* Every listing the walk asks for adds a row first (its directory's), so a listing beyond
   MAX_TREE_ITEMS + 1 cannot be asked, and each listing is cut at most once. TreeScan carries no
   count of the rows left (ui_tree.sats), so the walk spends a work budget of one unit per
   listing and per cut, twice MAX_TREE_ITEMS + 2; an exhausted budget cuts the listing (logged). *)
macdef TREE_SCAN_BUDGET = 8004

fun scan_run{b:nat} .<b>. (
    pf: !Ingress | budget: Budget(b),
    step: TreeScan,
    meta: &Buf >> _,
    text: &Buf >> _,
    n: &TreeRows >> _,
    cover: &TreeCover >> _
): void =
    case+ step of
    | ~TreeScanDone() => ()
    | ~TreeScanAsk(need, w) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = need_free(need)
                    val () = tree_walk_free(w)
                    val () = tree_cover_cut(cover, IngressTooLarge())
                    val () = println!(
                        "event=tree_scan status=rejected reason=more_listings_than_rows fallback=listing_cut"
                    )
                in
                    ()
                end
            | BudgetLeft() => scan_run(
                    pf | budget_spend(budget),
                    tree_scan_resume(w, ingress_answer(pf | need), meta, text, n, cover),
                    meta,
                    text,
                    n,
                    cover
                )
        )
    | ~TreeScanCut(path, rest) => let
            val () = log_warn(
                "ui_tree",
                "directory has more entries than MAX_TREE_ENTRIES; listing truncated",
                buffer_c_string(path)
            )
            val () = buf_free(path)
        in
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = tree_rest_free(rest)
                    val () = tree_cover_cut(cover, IngressTooLarge())
                    val () = println!(
                        "event=tree_scan status=rejected reason=more_listings_than_rows fallback=listing_cut"
                    )
                in
                    ()
                end
            | BudgetLeft() => scan_run(
                    pf | budget_spend(budget),
                    tree_scan_continue(rest, meta, text, n, cover),
                    meta,
                    text,
                    n,
                    cover
                )
        end

implement app_tree_scan(pf | path, depth, meta, text, n, sort) = let
    var cover: TreeCover = TreeWhole()
    val () = scan_run(
        pf | budget_make(TREE_SCAN_BUDGET),
        tree_scan_start(path, depth, n, sort, cover),
        meta,
        text,
        n,
        cover
    )
in
    cover
end

(* Whether the change took effect; a failure is reported here. *)
fun tree_op_done(path: Buf, event: string, a: Answer(nk_op)): bool = let
    val done = (
        case+ answer_done(a) of
        | ~EffectDone() => true
        | ~EffectFailed(_) => let
                val () = report_failure(event, buffer_c_string(path))
            in
                false
            end
    ): bool
    val () = buf_free(path)
in
    done
end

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
            val taken = tree_create_taken(ingress_answer(pf | NeedStat(need_path_of(path))))
        in
            if taken then let
                val () = println!(
                    "event=tree_create status=rejected reason=exists fallback=open_existing path=",
                    buffer_c_string(path)
                )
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

(* At most 1000 candidates are probed (tree_dup_plan). DupStep does not carry the probes
   left (ui_tree.sats), so the loop spends a work budget of that many steps. *)
macdef DUP_BUDGET = 1001

fun dup_run{b:nat} .<b>. (
    pf: !Ingress | budget: Budget(b),
    src: !Buf,
    step: DupStep,
    out_path: &Buf >> Buf
): bool =
    case+ step of
    | ~DupNone() => false
    | ~DupCopy(need) => ingress_told("tree_duplicate", answer_done(ingress_answer(pf | need)))
    | ~DupAsk(need, k) =>
        case+ budget_check(budget) of
        | BudgetExhausted() => let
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
            end
        | BudgetLeft() => dup_run(
                pf | budget_spend(budget),
                src,
                tree_dup_probe(src, k, ingress_answer(pf | need), out_path),
                out_path
            )

implement app_do_duplicate(pf | src, is_dir, out_path) =
    dup_run(pf | budget_make(DUP_BUDGET), src, tree_dup_plan(src, is_dir, out_path), out_path)

implement app_do_delete_in_vault(pf | vault, target, is_dir) =
    case+ tree_delete_in_vault_plan(vault, target) of
    | ~None_vt() => false
    | ~Some_vt(need) =>
        case+ tree_delete_in_vault_stat(target, is_dir, ingress_answer(pf | need)) of
        | ~TreeDeleteMissing() => false
        | ~TreeDeleteAsk(t) => let
                val done = op_run(pf | t)
                val () = if done then () else ()
            in
                tree_delete_gone(ingress_answer(pf | NeedStat(need_path_of(target))))
            end

implement app_do_move(pf | src, dst) =
    case+ ingress_rename(pf | buffer_c_string(src), buffer_c_string(dst)) of
    | ~EffectDone() => true
    | ~EffectFailed(_) => let
            val () = report_failure("tree_move", buffer_c_string(src))
        in
            false
        end

implement ensure_dir_report(pf | path) =
    if ingress_is_dir(pf | path) then
        ()
    else
        case+ ingress_mkdir(pf | path) of
        | ~EffectDone() => ()
        | ~EffectFailed(_) => report_failure("vault_dir_create", path)
