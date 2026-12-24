#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_source.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_types.sats"
#include "text/bidi/bidi_probe.hats"
staload "data_text/bidi/bidi_status.sats"
#include "support/test_text_scan.hats"
#include "./../../support/test_scalar_text.hats"

fun fixture_exhausted(): int = anth_die_int()

fun fixture_exhausted_at{k:nat}(count: int(k)): int(k) = let
    val code = anth_die_int()
in
    seen_int(airlock_int(code)) (* anth_die_int aborts; the code is only here to type the branch *);
    count
end

fun parse_cps{c,n,k:nat | 4 * (n + k) <= c} .<n>. (
    n: int(n),
    input: !Buf,
    p: int,
    en: int,
    cps: !BufN(c),
    count: int(k)
): [r:nat | r <= n + k] int(r) =
    if ige(p, en) then
        count
    else if n = 0 then
        fixture_exhausted_at(count)
    else let
        var next: int = test_text_skip_space(input, p, en)
    in
        if ige(next, en) then
            count
        else let
            val cp = test_text_hex(input, next, en)
            val () = bufn_set32(cps, count, airlock_int(cp))
        in
            parse_cps(n - 1, input, test_text_skip_space(input, next, en), en, cps, count + 1)
        end
    end

fun fixture(value: string): ScalarText = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val size = (
        case+ strlen_of(value) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    var input = buf_make(size + 1)
    val () = buf_append(input, c_str_ptr(value), size)
    val cap = size + 1
    val cps = bufn_make(4 * cap)
    val starts = bufn_make(4 * cap)
    val ends = bufn_make(4 * cap)
    val count = parse_cps(cap, input, 0, size, cps, 0)
    val () = buf_free(input)
in
    scalar_text_of(cps, starts, ends, count, 0)
end

fun check_pair(map: !PropertyMap(2)): Nat = let
    val text = fixture("0061 2067 05D0 2066 0062 2069 2069 05D1")
    val [wn:int] work = bidi_make(map, text)
    val () = bidi_match_isolates(work)
    val pairs =
        ieq(probe_match(work, 1), 6)
            andalso ieq(probe_match(work, 3), 5)
            andalso ieq(probe_match(work, 6), 1)
            andalso ieq(probe_match(work, 0), ~1)
    val base = bidi_paragraph_level(work, AutoLtr())
    val () = bidi_explicit_levels(work, base)
    val levels =
        ieq(probe_level(work, 1), 0)
            andalso ieq(probe_level(work, 2), 1)
            andalso ieq(probe_level(work, 3), 1)
            andalso ieq(probe_level(work, 4), 2)
            andalso ieq(probe_level(work, 5), 1)
            andalso ieq(probe_level(work, 6), 0)
    val () = bidi_dispose(work)
    val () = scalar_dispose(text)
in
    test_miss(pairs andalso levels andalso ieq(base, 0))
end

fun check_direction(map: !PropertyMap(2), value: string, expected: int): Nat = let
    val text = fixture(value)
    val [wn:int] work = bidi_make(map, text)
    val () = bidi_match_isolates(work)
    val level = bidi_paragraph_level(work, AutoLtr())
    val () = bidi_dispose(work)
    val () = scalar_dispose(text)
in
    test_miss(ieq(level, expected))
end

fun check_override(map: !PropertyMap(2)): Nat = let
    val text = fixture("202E 0061 2066 0062 2069 0063 202C 0064")
    val [wn:int] work = bidi_make(map, text)
    val () = bidi_match_isolates(work)
    val () = bidi_explicit_levels(work, 0)
    val classes =
        probe_not_ltr(work, 1)
            andalso probe_not_ltr(work, 2)
            andalso probe_is_ltr(work, 3)
            andalso probe_not_ltr(work, 4)
            andalso probe_is_ltr(work, 7)
    val levels =
        ieq(probe_level(work, 1), 1)
            andalso ieq(probe_level(work, 3), 2)
            andalso ieq(probe_level(work, 4), 1)
    val () = bidi_dispose(work)
    val () = scalar_dispose(text)
in
    test_miss(classes andalso levels)
end

fun check_properties(map: !PropertyMap(2)): Nat =
    if ieq(property_value(map, 1424), 1)
        andalso ieq(property_value(map, 1564), 2)
        andalso ieq(property_value(map, 65), 0)
        andalso ieq(property_value(map, 8204), 18)
    then
        0
    else
        1

fun check_all(map: !PropertyMap(2)): Nat =
    check_pair(map)
        + check_override(map)
        + check_properties(map)
        + check_direction(map, "2067 05D0 2069 0061", 0)
        + check_direction(map, "2067 05D0 0061", 0)
        + check_direction(map, "2066 0061 2069 05D0", 1)

fun run(): Nat =
    case+ property_load(text_file_read(argument_at(1)), BidiProperty()) of
    | ~PropertyRejected(error) => 1
    | ~PropertyLoaded(map) => let
            val before = mem_live()
            val errors: Nat = check_all(map)
            val balanced = test_miss(ieq(before, mem_live()))
            val () = property_dispose(map)
            val () = println!("event=bidi_core_conformance errors=", errors)
        in
            (errors + (balanced))
        end

implement main0() =
    if ine(argument_count(), 2) then
        exit(2)
    else if igt(run(), 0) then
        exit(1)
    else
        ()
