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
staload "os/files.sats"
staload "os/cstr.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_ligature_contracts.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
#include "font/opentype/layout/ot_layout_holder.hats"
#include "font/opentype/substitution/gsub_ligatures_holder.hats"
#include "font/opentype/tables/opentype_doors.hats"

fun gsub_ligatures_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubLigaturesRead = let
    val () = buf_index_borrow(b)
    val r = gsub_ligatures_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_lookup_span_t(b: !Buf, info: OtLayoutInfo, index: int): OtChild = let
    val () = buf_index_borrow(b)
    val r = ot_lookup_span(b, info, index)
    val () = buf_unindex_borrow(b)
in
    r
end

fun input{c,n,i:nat} .<n>. (n: int(n), v: !BufN(c), oracle: !Buf, at: int, i: int(i)): void =
    if n = 0 then
        ()
    else if 4 * i + 4 <= bufn_capacity(v) then let
        val () = bufn_set32(v, i, ot_fixture_read16(oracle, (at + (i * 2))))
    in
        input(n - 1, v, oracle, at, i + 1)
    end else
        ()

fun payload(b: !Buf, s: OtSpan, glyphs: int, oracle: !Buf, at: int): Nat =
    case+ gsub_ligatures_parse_t(b, s, glyphs) of
    | ~LigaturesRejected(e) => 1
    | ~LigaturesAccepted(t) => let
            val size = ot_fixture_read16(oracle, (at + 4))
            val expected = ot_fixture_read16(oracle, (at + 2))
            val vn = bufn_make(airlock_pos(max(size * 4, 1)))
            val () = (
                if size >= 0 then
                    input(size, vn, oracle, (at + 6), 0)
                else
                    println!("event=gsub_ligature_font status=rejected reason=negative_size")
            )
            val r = gsub_ligatures_match(b, t, vn, size, 0)
            val ok = r.matched andalso ieq(r.glyph, expected) andalso ieq(r.components, size)
            val () = bufn_free(vn)
            and () = gsub_ligatures_dispose(t)
        in
            if ok then 0 else 1
        end

fun lookup(b: !Buf, info: OtLayoutInfo, glyphs: int, oracle: !Buf, at: int): Nat = let
    val index = ot_fixture_read16(oracle, at)
in
    if ige(index, info.lookupCount) then
        1
    else let
        val child = ot_lookup_span_t(b, info, index)
    in
        case+ child.kind of
        | ChildMissing() => 1
        | ChildInvalid() => 1
        | ChildPresent() => let
                val s = child.span
            in
                if ilt(s.length, 8)
                    orelse ine(ot_fixture_word16(b, s, 0), 4)
                    orelse ine(ot_fixture_word16(b, s, 4), 1)
                then
                    1
                else let
                    val target = ot_test_child(s, ot_fixture_word16(b, s, 6), 8)
                in
                    case+ target.kind of
                    | ChildMissing() => 1
                    | ChildInvalid() => 1
                    | ChildPresent() => payload(b, target.span, glyphs, oracle, at)
                end
            end
    end
end

fun rows{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    info: OtLayoutInfo,
    glyphs: int,
    oracle: !Buf,
    at: int,
    acc: Nat
): Nat =
    if n = 0 then
        acc
    else let
        val size = ot_fixture_read16(oracle, (at + 4))
        val error: Nat = lookup(b, info, glyphs, oracle, at)
    in
        rows(n - 1, b, info, glyphs, oracle, (at + (6 + (size * 2))), (acc + error))
    end

fun reference(font: LigatureTestFont): Buf =
    case+ font of
    | LigatureLatin() => ot_fixture_words(
            "0003 0006 0CB6 0002 0C9A 0C49 0007 0CB4 0002 0C9A 0C43 0008 0BE3 0002 0049 004F"
        )
    | LigatureArabic() => ot_fixture_words(
            "0004 0005 0175 0002 0174 017E 000D 0131 0002 006B 012F 0027 00ED 0005 0008 0046 0044 0176 0051 0028 00EE 0003 0046 0044 0051"
        )

fun oracle(b: !Buf, info: OtLayoutInfo, glyphs: int, font: LigatureTestFont): Nat = let
    val o = reference(font)
    val count = ot_fixture_read16(o, 0)
    val errors: Nat =
        if count >= 0 then
            rows(count, b, info, glyphs, o, 2, 0)
        else
            1
    val () = buf_free(o)
in
    errors
end

fun gsub(b: !Buf, info: SfntInfo, font: LigatureTestFont): Nat =
    case+ sfnt_info_table(info, TableGsub()) of
    | ~NoSfntTable() => 1
    | ~HasSfntTable(s) =>
        case+ ot_layout_header_parse(b, s) of
        | ~HeaderRejected(e) => 1
        | ~HeaderAccepted(h) =>
            if not(ot_rows_fit(h.lookups, 2, h.lookupCount, 2)) then
                1
            else
                oracle(b, h, info.glyphs, font)

fun face(face: !SfntFace, font: LigatureTestFont): Nat = let
    val+ SfntFace(b, info, _) = face
in
    gsub(b, info, font)
end

implement ligature_test_font(path, font) =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(f) => let
            val errors: Nat = face(f, font)
            val () = sfnt_dispose(f)
        in
            errors
        end
