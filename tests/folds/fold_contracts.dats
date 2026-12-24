#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
#include "support/test_doc_load.hats"
staload "data_ast/folding/fold_region.sats"

fun check_lines{n:nat} .<n>. (
    remaining: int(n),
    hidden: !Buf,
    line: int,
    owner: int,
    finish: int,
    acc: Nat
): Nat =
    if remaining > 0 then let
        val expected =
            if igt(line, owner) andalso ilt(line, finish) then
                1
            else
                0
        val error: Nat =
            test_miss(ieq(fold_region_line_hidden(hidden, airlock_int(line)), expected))
    in
        check_lines(remaining - 1, hidden, line + 1, owner, finish, acc + error)
    end else
        acc

fun lines_checked(count: int, hidden: !Buf, owner: int, finish: int): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        check_lines(n, hidden, 0, owner, finish, 0)
    else
        1
end

fun check_row{nD1,tD1,n:nat}(
    d: !DocOf(nD1, tD1),
    regions: !FoldTableOf(n),
    row: DocRegion
): Nat = let
    val owner = row.owner
    val finish = row.fend
    val offset = row.offset
    var hidden: Buf = buf_make(1)
    val () = fold_add(d, offset)
    val () = fold_regions_compute_hidden(d, regions, hidden)
    val folded = lines_checked(doc_nlines(d), hidden, owner, finish)
    val () = fold_del(d, offset)
    val () = fold_regions_compute_hidden(d, regions, hidden)
    val opened = lines_checked(doc_nlines(d), hidden, ~1, 0)
    val () = buf_free(hidden)
    val () = println!("region owner=", owner, " end=", finish, " kind=", row.kind)
in
    folded + opened
end

fun check_regions{nD1,tD1:nat}{n,i:nat | i <= n} .<n-i>. (
    d: !DocOf(nD1, tD1),
    regions: !FoldTableOf(n),
    n: int(n),
    i: int(i),
    acc: Nat
): Nat =
    if i < n then let
        val errors: Nat = check_row(d, regions, fold_region_at(regions, i))
    in
        check_regions(d, regions, n, i + 1, acc + errors)
    end else
        acc

fun run(path: string): Nat = let
    val before = mem_live()
    var d: Doc = doc_open()
    val loaded = doc_load(d, path)
    var regions: FoldTable = fold_table_make(1)
    val () = fold_rejections_free(fold_region_build(d, regions))
    val count = fold_region_count(regions)
    val errors: Nat = check_regions(d, regions, count, 0, 0)
    (* A line that owns no record is ~1. *)
    val lookups = test_miss(fold_region_of_line(regions, doc_nlines(d)) = ~1)
    val () = fold_table_free(regions)
    val () = pending_work_publish(doc_free(d))
    val health = test_miss(loaded andalso ieq(before, mem_live()))
in
    errors + lookups + health
end

implement main0() =
    if ine(argument_count(), 2) then
        exit(2)
    else let
        val errors: Nat = run(argument_at(1))
        val () = println!("event=fold_contracts errors=", errors)
    in
        if igt(errors, 0) then exit(1) else ()
    end
