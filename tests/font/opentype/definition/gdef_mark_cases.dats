#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_header.sats"
staload "data_font/opentype/definition/gdef_marks.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/definition/gdef_contracts.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
#include "font/opentype/tables/opentype_doors.hats"

fun marks_bound{n:nat}(b: !BufN(n), h: GdefHeaderInfo, glyphs: int): GdefMarksRead =
    case+ gdef_header_bind{n}(b, h) of
    | ~None_vt() => GdefMarksRejected(ot_error(OtBounds(), h.span))
    | ~Some_vt(bound) => let
            val g = ot_glyph_domain_of(glyphs)
        in
            if g > 0 then
                gdef_marks_parse_n(b, bound, g)
            else
                GdefMarksRejected(ot_error(OtGlyphDomain(), h.span))
        end

fun gdef_marks_parse_t(b: !Buf, h: GdefHeaderInfo, glyphs: int): GdefMarksRead = let
    val () = buf_index_borrow(b)
    val r = marks_bound(b, h, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun contains_bound{nb:nat}(b: !BufN(nb), sets: !GdefMarkSets, index: int, gid: int): bool = let
    val len = bufn_len(b)
    val i = ot_glyph_domain_of(index)
    and g = ot_glyph_domain_of(gid)
in
    if not(ieq(i, index) andalso ieq(g, gid)) then
        false
    else if gdef_mark_image(sets) = len then
        gdef_mark_contains_n(b, sets, i, g)
    else
        false
end

fun gdef_mark_contains_t(b: !Buf, sets: !GdefMarkSets, index: int, gid: int): bool = let
    val () = buf_index_borrow(b)
    val r = contains_bound(b, sets, index, gid)
    val () = buf_unindex_borrow(b)
in
    r
end

fun fixture(): Buf =
    ot_fixture_words(
        "0001 0002 0000 0000 0000 0000 000E 0001 0002 0000 000C 0000 0016 0001 0003 0001 0003 0005 0002 0001 0003 0006 0000"
    )

fun expected(index: int, gid: int): bool =
    if ieq(index, 0) then
        ieq(gid, 1) orelse ieq(gid, 3) orelse ieq(gid, 5)
    else if ieq(index, 1) then
        ige(gid, 3) andalso ile(gid, 6)
    else
        false

fun compare{n:nat} .<n>. (n: int(n), b: !Buf, sets: !GdefMarkSets, gid: int, errors: Nat): Nat =
    if n = 0 then
        errors
    else let
        val a = gdef_mark_contains_t(b, sets, 0, gid) = expected(0, gid)
        val c = gdef_mark_contains_t(b, sets, 1, gid) = expected(1, gid)
        val d =
            not(gdef_mark_contains_t(b, sets, ~1, gid) orelse gdef_mark_contains_t(b, sets, 2, gid))
    in
        compare(n - 1, b, sets, (gid + 1), (errors + test_miss(a andalso c andalso d)))
    end

fun parsed(b: !Buf, h: GdefHeaderInfo): Nat =
    case+ gdef_marks_parse_t(b, h, 16) of
    | ~GdefMarksRejected(e) => 1
    | ~GdefMarksAccepted(sets) => let
            val count = gdef_mark_set_count(sets)
            val errors: Nat = compare(18, b, sets, ~1, 0)
            (* The sets were bound to the image they were parsed from: read with another length they find nothing. *)
            val full = buf_len(b)
            val shrunk = buf_set_len_checked(b, airlock_int(full - 2))
            val moved = gdef_mark_contains_t(b, sets, 0, 1)
            val restored = buf_set_len_checked(b, full)
            val () = gdef_marks_dispose(sets)
        in
            (errors
                + test_miss(ieq(count, 2))
                + test_miss(shrunk andalso not(moved) andalso restored))
        end

fun valid(): Nat = let
    val b = fixture()
    val errors: Nat =
        case+ gdef_header_parse(b, ot_fixture_span(b)) of
        | ~GdefHeaderRejected(e) => 1
        | ~GdefHeaderAccepted(h) => parsed(b, h)
    val () = buf_free(b)
in
    errors
end

fun rejected(b: !Buf): Nat =
    case+ gdef_header_parse(b, ot_fixture_span(b)) of
    | ~GdefHeaderRejected(e) => 0
    | ~GdefHeaderAccepted(h) =>
        case+ gdef_marks_parse_t(b, h, 16) of
        | ~GdefMarksRejected(e) => 0
        | ~GdefMarksAccepted(sets) => let
                val () = gdef_marks_dispose(sets)
            in
                1
            end

fun truncated{n:nat} .<n>. (n: int(n), b: !Buf, length: int, errors: Nat): Nat =
    if n = 0 then
        errors
    else let
        val sized = buf_set_len_checked(b, airlock_int(8 + length))
        val next = (if sized then rejected(b) else 1): Nat
    in
        truncated(n - 1, b, (length + 1), errors + next)
    end

fun prefixes(): Nat = let
    val b = fixture()
    val errors: Nat = truncated(46, b, 0, 0)
    val () = buf_free(b)
in
    errors
end

fun invalid(at: int, value: int): Nat = let
    val b = fixture()
    val () = ot_fixture_put16(b, at, value)
    val errors: Nat = rejected(b)
    val () = buf_free(b)
in
    errors
end

fun empty(): Nat = let
    val b = ot_fixture_words("0001 0000 0000 0000 0000 0000")
    val errors: Nat =
        case+ gdef_header_parse(b, ot_fixture_span(b)) of
        | ~GdefHeaderRejected(e) => 1
        | ~GdefHeaderAccepted(h) =>
            case+ gdef_marks_parse_t(b, h, 16) of
            | ~GdefMarksRejected(e) => 1
            | ~GdefMarksAccepted(sets) => let
                    val count = gdef_mark_set_count(sets)
                    val hit = gdef_mark_contains_t(b, sets, 0, 1)
                    val equal = ieq(count, 0) andalso not(hit)
                    val () = gdef_marks_dispose(sets)
                in
                    if equal then 0 else 1
                end
    val () = buf_free(b)
in
    errors
end

implement gdef_test_marks() =
    valid()
        + empty()
        + prefixes()
        + invalid(14, 2)
        + invalid(20, 0)
        + invalid(20, 8)
        + invalid(18, WORD16_SIGN_BIT)
        + invalid(24, WORD16_MAX_VALUE)
        + invalid(32, 1)
        + invalid(42, 16)
        + invalid(44, 1)
