#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_ast/document/doc.sats"

(* BUG-044: fold k is stored at word k. Thousands of folds must neither abort
   the strict Buf accessors nor disturb has/del/shift/edit. *)

#define NFOLDS 2000

fun fill_text{n:nat} .<n>. (remaining: int(n), d: &Doc >> Doc): void =
    if remaining > 0 then let
        val () = doc_insert(d, c_str_ptr("abcdefghi\n"), 10)
    in
        fill_text(remaining - 1, d)
    end else
        ()

fun add_all{nD1,tD1:nat}{n:nat} .<n>. (remaining: int(n), d: !DocOf(nD1, tD1), k: int): void =
    if remaining > 0 then let
        val () = fold_add(d, 10 * k)
    in
        add_all(remaining - 1, d, k + 1)
    end else
        ()

fun del_step{nD1,tD1:nat}{n:nat} .<n>. (
    remaining: int(n),
    d: !DocOf(nD1, tD1),
    k: int,
    shift: int
): void =
    if remaining > 0 then let
        val () = fold_del(d, (10 * k) + shift)
    in
        del_step(remaining - 1, d, k + 2, shift)
    end else
        ()

(* Count of k in [k, k+remaining) with fold_has(10k+shift) <> expected_for(k odd) *)
fun bad_has{nD1,tD1:nat}{n:nat} .<n>. (
    remaining: int(n),
    d: !DocOf(nD1, tD1),
    k: int,
    shift: int,
    only_odd: bool,
    acc: int
): int =
    if remaining > 0 then let
        val odd = ieq(k % 2, 1)
        val want = if only_odd then odd else true
        val got = fold_has(d, (10 * k) + shift)
        val bad = (if got = want then 0 else 1): int
    in
        bad_has(remaining - 1, d, k + 1, shift, only_odd, acc + bad)
    end else
        acc

implement main0() = let
    val before = mem_live()
    var d: Doc = doc_open()
    val () = fill_text(NFOLDS, d)
    val () = add_all(NFOLDS, d, 0)
    val () = add_all(NFOLDS, d, 0)
    val e1 = if ieq(fold_count(d), NFOLDS) then 0 else 1
    val e2 = bad_has(NFOLDS, d, 0, 0, false, 0)
    val e3 = if fold_has(d, 3) then 1 else 0
    val () = del_step(NFOLDS / 2, d, 0, 0)
    val e4 = if ieq(fold_count(d), NFOLDS / 2) then 0 else 1
    val e5 = bad_has(NFOLDS, d, 0, 0, true, 0)
    val () = folds_apply_edit(d, 0, 0, 5)
    val e6 = bad_has(NFOLDS, d, 0, 5, true, 0)
    val e7 = if ieq(fold_count(d), NFOLDS / 2) then 0 else 1
    val () = del_step(NFOLDS / 2, d, 1, 5)
    val e8 = if ieq(fold_count(d), 0) then 0 else 1
    val () = doc_free(d)
    val e9 = if ieq(before, mem_live()) then 0 else 1
    val errors =
        (((e1: int) + e2) + ((e3: int) + (e4: int)))
            + (((e5: int) + e6) + (((e7: int) + (e8: int)) + (e9: int)))
    val () = println!("event=fold_many_contracts errors=", errors)
in
    if igt(errors, 0) then exit(1) else ()
end
