#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_sequence_contracts.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
#include "font/opentype/substitution/gsub_single_holder.hats"

fun gsub_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubSingleRead = let
    val () = buf_index_borrow(b)
    val r = gsub_single_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_extension_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    domain: OtLayoutDomain(kind)
): OtExtensionRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_extension_parse(b, span, domain)
    val () = buf_unindex_borrow(b)
in
    r
end

fun target{kind:int}(b: !Buf, domain: OtLayoutDomain(kind), expected: int): Nat =
    case+ ot_extension_parse_t(b, ot_fixture_span(b), domain) of
    | ~ExtensionRejected(e) => 1
    | ~ExtensionAccepted(v) => if ieq(v.span.offset, expected) then 0 else 1

fun reject{kind:int}(b: !Buf, domain: OtLayoutDomain(kind)): Nat =
    case+ ot_extension_parse_t(b, ot_fixture_span(b), domain) of
    | ~ExtensionRejected(e) => 0
    | ~ExtensionAccepted(v) => 1

fun change(at: int, value: int): Nat = let
    val b = ot_fixture_words("0001 0001 0000 0008 0001")
    val () = ot_fixture_put16(b, at, value)
    val errors: Nat = reject(b, OtSubstitution())
    val () = buf_free(b)
in
    errors
end

fun cuts{n:nat} .<n>. (n: int(n), b: !Buf, length: Nat, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val s = @{offset = 8, length = length}
        val error = (
            case+ ot_extension_parse_t(b, s, OtSubstitution()) of
            | ~ExtensionRejected(e) => 0
            | ~ExtensionAccepted(v) => 1
        ): Nat
    in
        cuts(n - 1, b, (length + 1), (acc + error))
    end

fun extended_single(b: !Buf): Nat =
    case+ ot_extension_parse_t(b, ot_fixture_span(b), OtSubstitution()) of
    | ~ExtensionRejected(e) => 1
    | ~ExtensionAccepted(v) =>
        case+ gsub_single_parse_t(b, v.span, 2) of
        | ~SingleRejected(e) => 1
        | ~SingleAccepted(t) => let
                val r = gsub_single_query(b, t, 0)
                val ok = r.matched andalso ieq(r.glyph, 1)
                val () = gsub_single_dispose(t)
            in
                if ok then 0 else 1
            end

fun large(): Nat = let
    var b = ot_fixture_words("0001 0001 0001 0000")
    val () = buf_extend(b, 65556)
    val () = fixture_put16(b, 65544, 1)
    and () = fixture_put16(b, 65546, 6)
    val () = fixture_put16(b, 65548, 1)
    and () = fixture_put16(b, 65550, 1)
    val () = fixture_put16(b, 65552, 1)
    and () = fixture_put16(b, 65554, 0)
    val errors: Nat = target(b, OtSubstitution(), 65544) + extended_single(b)
    val () = buf_free(b)
in
    errors
end

implement sequence_test_extension() = let
    val b = ot_fixture_words("0001 0001 0000 0008 0001")
    val errors: Nat =
        target(b, OtSubstitution(), 16) + target(b, OtPositioning(), 16) + cuts(10, b, 0, 0)
    val () = ot_fixture_put16(b, 2, 9)
    val rejected = reject(b, OtPositioning())
    val () = buf_free(b)
in
    errors
        + rejected
        + large()
        + change(0, 2)
        + change(2, 0)
        + change(2, 7)
        + change(2, 9)
        + change(4, WORD16_SIGN_BIT)
        + change(6, 0)
        + change(6, 7)
        + change(6, 9)
        + change(6, WORD16_MAX_VALUE)
end
