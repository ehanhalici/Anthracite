#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_ast/document/doc.sats"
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

fun check_row{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    regions: &Buf >> _,
    index: int,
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

(* A record the table does not hold is one error. *)
fun check_one{nD1,tD1:nat}(d: !DocOf(nD1, tD1), regions: &Buf >> _, index: int): Nat =
    case+ fold_region_row(regions, index) of
    | ~Some_vt(row) => check_row(d, regions, index, row)
    | ~None_vt() => 1

fun check_regions{nD1,tD1:nat}{n:nat} .<n>. (
    remaining: int(n),
    d: !DocOf(nD1, tD1),
    regions: &Buf >> _,
    index: int,
    acc: Nat
): Nat =
    if remaining > 0 then let
        val errors: Nat = check_one(d, regions, index)
    in
        check_regions(remaining - 1, d, regions, index + 1, acc + errors)
    end else
        acc

fun regions_checked{nD1,tD1:nat}(count: int, d: !DocOf(nD1, tD1), regions: &Buf >> Buf): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        check_regions(n, d, regions, 0, 0)
    else
        1
end

fun run(path: string): Nat = let
    val before = mem_live()
    var d: Doc = doc_open()
    val loaded = doc_load(d, path)
    var regions: Buf = buf_make(1)
    val @{count = count, rejected = rejected} = fold_region_build(d, regions)
    val () = fold_rejections_free(rejected)
    val errors: Nat = regions_checked(count, d, regions)
    (* The count agrees with the build, and a line or offset that owns no record is ~1. *)
    val lookups = test_miss(ieq(fold_region_count(regions), count)
        andalso ieq(fold_region_of_line(regions, ~5), ~1)
        andalso ieq(fold_region_find_by_offset(regions, ~7), ~1))
    val () = buf_free(regions)
    val () = doc_free(d)
    val health = test_miss(loaded andalso ieq(before, mem_live()))
in
    errors + lookups + health
end

implement main0() =
    if ine(c_argc(), 2) then
        exit(2)
    else let
        val errors: Nat = run(c_argv(1))
        val () = println!("event=fold_contracts errors=", errors)
    in
        if igt(errors, 0) then exit(1) else ()
    end
