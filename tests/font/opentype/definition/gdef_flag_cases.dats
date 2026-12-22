#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"
staload "font/opentype/definition/gdef_contracts.sats"

fun masked(code: int, mask: int): bool =
    ine(g0uint2int_uint_int(g0uint_land(g0int2uint_int_uint(code), g0int2uint_int_uint(mask))), 0)

fun mark_expected(code: int, attachment: int, member: bool): bool =
    if masked(code, 8) then
        true
    else if masked(code, 16) then
        not(member)
    else
        igt(code / 256, 0) andalso ine(code / 256, attachment)

fun expected(code: int, k: GdefGlyphKind, attachment: int, member: bool): bool =
    case+ k of
    | GlyphUnclassified() => false
    | GlyphComponent() => false
    | GlyphBase() => masked(code, 2)
    | GlyphLigature() => masked(code, 4)
    | GlyphMark() => mark_expected(code, attachment, member)

fun compare(code: int, f: OtLookupFlags, k: GdefGlyphKind, attachment: int, member: bool): Nat =
    if expected(code, k, attachment, member)
        = ot_lookup_skips_context(f, k, ot_fixture_glyph(attachment), member)
    then
        0
    else
        1

fun kinds(code: int, f: OtLookupFlags, attachment: int, member: bool): Nat =
    compare(code, f, GlyphUnclassified(), attachment, member)
        + compare(code, f, GlyphBase(), attachment, member)
        + compare(code, f, GlyphLigature(), attachment, member)
        + compare(code, f, GlyphMark(), attachment, member)
        + compare(code, f, GlyphComponent(), attachment, member)

fun accepted(code: int, f: OtLookupFlags): Nat =
    kinds(code, f, 0, false)
        + kinds(code, f, 0, true)
        + kinds(code, f, code / 256, false)
        + kinds(code, f, code / 256, true)
        + kinds(code, f, ((code / 256) + 1), false)
        + kinds(code, f, ((code / 256) + 1), true)

fun check(code: Int): Nat =
    case+ ot_lookup_flags_of(code) of
    | ~FlagsRejected(e) =>
        if ilt(code, 0) orelse igt(code, WORD16_MAX_VALUE) orelse masked(code, 224) then
            0
        else
            1
    | ~FlagsAccepted(f) => if masked(code, 224) then 1 else accepted(code, f)

fun codes{n:nat} .<n>. (n: int(n), code: Int, errors: Nat): Nat =
    if n = 0 then
        errors
    else
        codes(n - 1, (code + 1), (errors + (check(code))))

implement gdef_test_flags() = codes(WORD16_MODULUS, 0, 0) + check(~1) + check(WORD16_MODULUS)
