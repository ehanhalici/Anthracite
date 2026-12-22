#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/tables/opentype_contracts.sats"
#include "font/opentype/tables/ot_coverage_holder.hats"

datatype Stress =
      CoverageList
    | CoverageRanges
    | ClassList
    | ClassRanges

fun header_size(test: Stress): int =
    case+ test of
    | CoverageList() => 4
    | CoverageRanges() => 4
    | ClassList() => 6
    | ClassRanges() => 4

fun row_size(test: Stress): int =
    case+ test of
    | CoverageList() => 2
    | CoverageRanges() => 6
    | ClassList() => 2
    | ClassRanges() => 6

fun header(b: !Buf, test: Stress, count: int): void =
    case+ test of
    | CoverageList() => (ot_fixture_put16(b, 0, 1); ot_fixture_put16(b, 2, count))
    | CoverageRanges() => (ot_fixture_put16(b, 0, 2); ot_fixture_put16(b, 2, count))
    | ClassList() =>
        (ot_fixture_put16(b, 0, 1); ot_fixture_put16(b, 2, 0); ot_fixture_put16(b, 4, count))
    | ClassRanges() => (ot_fixture_put16(b, 0, 2); ot_fixture_put16(b, 2, count))

fun range_row(b: !Buf, index: int, value: int): void = let
    val at = (4 + (index * 6))
in
    ot_fixture_put16(b, at, index);
    ot_fixture_put16(b, (at + 2), index);
    ot_fixture_put16(b, (at + 4), value)
end

fun row(b: !Buf, test: Stress, index: int): void =
    case+ test of
    | CoverageList() => ot_fixture_put16(b, (4 + (index * 2)), index)
    | CoverageRanges() => range_row(b, index, index)
    | ClassList() => ot_fixture_put16(b, (6 + (index * 2)), index % 7)
    | ClassRanges() => range_row(b, index, index % 7)

fun fill{n:nat} .<n>. (n: int(n), b: !Buf, test: Stress, index: int): void =
    if n = 0 then
        ()
    else let
        val () = row(b, test, index)
    in
        fill(n - 1, b, test, (index + 1))
    end

fun fixture(test: Stress, count: int): Buf = let
    val size = airlock_int((8 + (header_size(test) + (row_size(test) * count))))
    val rows = airlock_int(count)
    var b = buf_make(size)
in
    if size >= 0 then (
        if rows >= 0 then let
            val () = buf_extend(b, size)
            val () = header(b, test, count)
            val () = fill(rows, b, test, 0)
        in
            b
        end else let
            val () = buf_free(b)
            val () = println!("event=test_fixture status=rejected reason=negative_count")
        in
            anth_die_box()
        end
    ) else let
        val () = buf_free(b)
        val () = println!("event=test_fixture status=rejected reason=negative_size")
    in
        anth_die_box()
    end
end

fun ot_coverage_index_t(b: !Buf, coverage: OtCoverageInfo, glyph: int): OtIndexOf = let
    val () = buf_index_borrow(b)
    val r = ot_coverage_index_n(b, coverage, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

(* The class of a glyph of a definition bound to its image, ~1 when it does not bind. *)
fun bound_class{n,m:nat | m <= n}(b: !BufN(n), len: int(m), classes: OtClassInfo, glyph: int): int =
    case+ ot_classdef_bind(len, classes) of
    | ~None_vt() => ~1
    | ~Some_vt(bound) => ot_classdef_value_bound_at{n,m}(b, bound, ot_fixture_glyph(glyph))

fun ot_classdef_value_t(b: !Buf, classes: OtClassInfo, glyph: int): int = let
    val () = buf_index_borrow(b)
    val r = bound_class(b, bufn_len(b), classes, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun coverage_query{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    c: OtCoverageInfo,
    gid: int,
    errors: Nat
): Nat =
    if n = 0 then
        errors
    else let
        val got = ot_coverage_index_t(b, c, gid)
        val valid = ige(gid, 0) andalso ilt(gid, WORD16_MAX_VALUE)
        val equal =
            if valid then
                got.found andalso ieq(got.index, gid)
            else
                not(got.found)
    in
        coverage_query(n - 1, b, c, (gid + 1), (errors + test_miss(equal)))
    end

fun class_query{n:nat} .<n>. (n: int(n), b: !Buf, c: OtClassInfo, gid: int, errors: Nat): Nat =
    if n = 0 then
        errors
    else let
        val got = ot_classdef_value_t(b, c, gid)
        val want =
            if ige(gid, 0) andalso ilt(gid, WORD16_MAX_VALUE) then
                (gid % 7)
            else
                0
    in
        class_query(n - 1, b, c, (gid + 1), (errors + test_miss(ieq(got, want))))
    end

fun coverage(b: !Buf): Nat =
    case+ ot_coverage_parse(b, ot_fixture_span(b), WORD16_MAX_VALUE) of
    | ~CoverageRejected(e) => 1
    | ~CoverageAccepted(c) => coverage_query(65538, b, c, ~1, 0)

fun classes(b: !Buf): Nat =
    case+ ot_classdef_parse(b, ot_fixture_span(b), WORD16_MAX_VALUE) of
    | ~ClassRejected(e) => 1
    | ~ClassAccepted(c) => class_query(65538, b, c, ~1, 0)

fun check(test: Stress): Nat = let
    val b = fixture(test, WORD16_MAX_VALUE)
    val errors: Nat =
        case+ test of
        | CoverageList() => coverage(b)
        | CoverageRanges() => coverage(b)
        | ClassList() => classes(b)
        | ClassRanges() => classes(b)
    val () = buf_free(b)
in
    errors
end

implement ot_test_stress() =
    check(CoverageList()) + check(CoverageRanges()) + check(ClassList()) + check(ClassRanges())
