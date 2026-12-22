#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/folding/fold_region.sats"
#include "data_ast/folding/private/fold_region/fold_table.hats"
#include "data_ast/folding/private/fold_region/regions_merge_sort.hats"

macdef TERNARY_CASE_COUNT = 6561 (* Every eight-owner sequence over {0,1,2}. *)
macdef OWNER_LAST = 1073741821 (* The last owner a region may have. *)

typedef OwnerLine = [o:nat | o + 2 <= SZ_MAX] int(o)

(* How the owners of a case follow each other. *)
datatype Owners =
    | OwnersExtreme
    | OwnersFalling
    | OwnersTernary (* the base-3 digits of the case's code, the first record's lowest *)

fn owner_fixture{i,n:nat | i < n; n <= FR_RECORDS_MAX}(
    i: int(i),
    n: int(n),
    owners: Owners,
    code: Nat
): OwnerLine =
    case+ owners of
    | OwnersExtreme() => if arith_nmod(i, 2) = 0 then OWNER_LAST else 0
    | OwnersFalling() => n - i
    | OwnersTernary() => arith_nmod(code, 3)

(* Record i keeps i in its offset and i % 3 in its kind; its end follows its owner. *)
fn region_blank():<> DocRegion = @{owner = 0, fend = 2, offset = 0, kind = 0}

fun fill{l:addr}{n,i:nat | i <= n; n <= FR_RECORDS_MAX} .<n-i>. (
    rows: !arrayptr(DocRegion, l, n),
    n: int(n),
    i: int(i),
    owners: Owners,
    code: Nat
): void =
    if i < n then let
        val owner = owner_fixture(i, n, owners, code)
        val row: DocRegion = @{
            owner = owner,
            fend = arith_add(owner, 2),
            offset = i,
            kind = arith_nmod(i, 3)
        }
        val () = arrayptr_set_at_gint<DocRegion>(rows, i, row)
    in
        fill(rows, n, i + 1, owners, arith_ndiv(code, 3))
    end else
        ()

fun ordered{n,i:nat | i < n}(regions: !FoldTableOf(n), i: int(i), row: DocRegion): bool =
    if i = 0 then
        true
    else let
        val previous = fold_region_at(regions, i - 1)
    in
        previous.owner < row.owner
            orelse (previous.owner = row.owner andalso previous.offset < row.offset)
    end

(* The record carries the index it had: one never seen before, whose record in the original has the
   same fields. *)
fun record_ok{l,k:addr}{n:nat}(
    original: !arrayptr(DocRegion, l, n),
    seen: !arrayptr(bool, k, n),
    n: int(n),
    row: DocRegion
): bool = let
    val source = row.offset
in
    if source < n then let
        val fresh = not(arrayptr_get_at_gint<bool>(seen, source))
        val () = arrayptr_set_at_gint<bool>(seen, source, true)
        val was = arrayptr_get_at_gint<DocRegion>(original, source)
    in
        fresh andalso row.owner = was.owner andalso row.fend = was.fend andalso row.kind = was.kind
    end else
        false
end

fun verify{l,k:addr}{n,i:nat | i <= n; n <= FR_RECORDS_MAX} .<n-i>. (
    regions: !FoldTableOf(n),
    original: !arrayptr(DocRegion, l, n),
    seen: !arrayptr(bool, k, n),
    n: int(n),
    i: int(i),
    errors: Nat
): Nat =
    if i < n then let
        val row = fold_region_at(regions, i)
        val sorted = ordered(regions, i, row)
        val record = record_ok(original, seen, n, row)
        val error: Nat = test_miss(sorted andalso record)
    in
        verify(regions, original, seen, n, i + 1, errors + error)
    end else
        errors

fun run_case{n:nat | n <= FR_RECORDS_MAX}(count: int(n), owners: Owners, code: Nat): Nat = let
    val before = mem_live()
    val rows = mem_array_make_elt<DocRegion>(i2sz(count), region_blank())
    val () = fill(rows, count, 0, owners, code)
    val original = mem_array_make_elt<DocRegion>(i2sz(count), region_blank())
    val () = fill(original, count, 0, owners, code)
    val seen = mem_array_make_elt<bool>(i2sz(count), false)
    val regions = FoldTableOf(rows, count, count)
    val () = regions_sort(regions)
    val errors: Nat = verify(regions, original, seen, count, 0, 0)
    val () = fold_table_free(regions)
    val () = mem_array_free(original, i2sz(count))
    val () = mem_array_free(seen, i2sz(count))
    val leak = test_miss(ieq(before, mem_live()))
in
    errors + leak
end

fun exhaustive{n:nat} .<n>. (left: int(n), code: Nat, acc: Nat): Nat =
    if left > 0 then
        exhaustive(left - 1, code + 1, acc + run_case(8, OwnersTernary, code))
    else
        acc

fun growth{n:nat}{c:nat | c <= FR_RECORDS_MAX} .<n>. (left: int(n), count: int(c), acc: Nat): Nat =
    if left > 0 then let
        val errors: Nat = run_case(count, OwnersFalling, 0)
        val () = println!("event=region_sort count=", count, " errors=", errors)
    in
        if count <= 33554431 then
            growth(left - 1, count * 2, acc + errors)
        else
            acc + errors
    end else
        acc

implement main0() = let
    val small: Nat =
        run_case(0, OwnersTernary, 0)
            + run_case(1, OwnersTernary, 0)
            + run_case(8, OwnersExtreme, 0)
    val errors: Nat = small + exhaustive(TERNARY_CASE_COUNT, 0, 0) + growth(17, 1, 0)
    val () = println!("event=region_sort_contracts errors=", errors)
in
    if igt(errors, 0) then exit(1) else ()
end
