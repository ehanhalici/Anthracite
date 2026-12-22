#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/tables/opentype_contracts.sats"

fun ot_classdef_value_t(
    b: !Buf,
    classes: OtClassInfo,
    glyph: int
): [r:int | r >= 0; r <= 65535] int(r) = let
    val () = buf_index_borrow(b)
    val r = ot_classdef_value_n(b, classes, ot_fixture_glyph(glyph))
    val () = buf_unindex_borrow(b)
in
    r
end

(* A bound definition reads with no comparison against the image; a descriptor outside the image or with rows
   outside its span does not bind. *)
fun bound_with{n,m:nat | m <= n}(b: !BufN(n), len: int(m), classes: OtClassInfo, glyph: int): int =
    case+ ot_classdef_bind(len, classes) of
    | ~None_vt() => ~1
    | ~Some_vt(bound) => ot_classdef_value_bound_at{n,m}(b, bound, airlock_int(glyph))

fun ot_classdef_bound_t(b: !Buf, classes: OtClassInfo, glyph: int): int = let
    val () = buf_index_borrow(b)
    val len = bufn_len(b)
    val r = bound_with(b, len, classes, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun unbound_t(b: !Buf, classes: OtClassInfo): bool = let
    val () = buf_index_borrow(b)
    val len = bufn_len(b)
    val r = (
        case+ ot_classdef_bind(len, classes) of
        | ~None_vt() => true
        | ~Some_vt(bound) => false
    ): bool
    val () = buf_unindex_borrow(b)
in
    r
end

datatype ClassCase =
      ClList
    | ClRanges
    | ClEmpty

fun expected(test: ClassCase, gid: int): int =
    case+ test of
    | ClList() =>
        if ieq(gid, 2) then
            1
        else if ieq(gid, 4) then
            WORD16_MAX_VALUE
        else
            0
    | ClRanges() =>
        if ieq(gid, 0) orelse ieq(gid, 1) then
            1
        else if ieq(gid, UNICODE_REPLACEMENT_SCALAR) orelse ieq(gid, 65534) then
            WORD16_MAX_VALUE
        else
            0
    | ClEmpty() => 0

fun compare{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    c: OtClassInfo,
    test: ClassCase,
    gid: int,
    errors: Nat
): Nat =
    if n = 0 then
        errors
    else let
        val want = expected(test, gid)
        val got = ot_classdef_value_t(b, c, gid)
        val bound = ot_classdef_bound_t(b, c, gid)
    in
        compare(
            n - 1,
            b,
            c,
            test,
            (gid + 1),
            (errors + test_miss(ieq(got, want)) + test_miss(ieq(bound, got)))
        )
    end

fun parsed(b: !Buf, test: ClassCase, maximum: int): Nat =
    case+ ot_classdef_parse(b, ot_fixture_span(b), WORD16_MAX_VALUE) of
    | ~ClassRejected(e) => 1
    | ~ClassAccepted(c) => let
            val outside: OtClassInfo = @{
                span = @{offset = buf_len(b), length = 6},
                encoding = c.encoding,
                count = c.count,
                first = c.first,
                maximum = c.maximum
            }
            val longer: OtClassInfo = @{
                span = c.span,
                encoding = c.encoding,
                count = 65535,
                first = c.first,
                maximum = c.maximum
            }
            val bind_errors = test_miss(unbound_t(b, outside)) + test_miss(unbound_t(b, longer))
        in
            (compare(65538, b, c, test, ~1, 0) + test_miss(ieq(c.maximum, maximum)) + bind_errors)
        end

fun check(s: string, test: ClassCase, maximum: int): Nat = let
    val baseline = mem_live()
    val b = ot_fixture_words(s)
    val errors: Nat = parsed(b, test, maximum)
    val () = buf_free(b)
in
    (errors + test_miss(ieq(mem_live(), baseline)))
end

implement ot_test_classes() = let
    val a = check("0001 0002 0003 0001 0000 FFFF", ClList(), WORD16_MAX_VALUE)
    val b = check(
        "0002 0003 0000 0001 0001 0003 0003 0000 FFFD FFFE FFFF",
        ClRanges(),
        WORD16_MAX_VALUE
    )
    val c = check("0001 0000 0000", ClEmpty(), 0)
    val d = check("0002 0000", ClEmpty(), 0)
in
    a + b + c + d
end
