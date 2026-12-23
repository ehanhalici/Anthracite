#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_tags.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/layout/ot_layout_feature_set.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/layout/ot_layout_contracts.sats"
#include "font/opentype/layout/ot_layout_plan_probe.hats"

(* Pinned-font oracle, independently decoded from raw font tables with struct.
   This checks topology/feature provenance, not shaped glyph output. *)
fun latin{kind:int}(domain: OtLayoutDomain(kind)): Buf =
    case+ domain of
    | OtSubstitution() => ot_fixture_words("0001 0001 0001 0001")
    | OtPositioning() => ot_fixture_words("0002 0006 0001 0001 0007 0001 0001")

fun arabic{kind:int}(domain: OtLayoutDomain(kind)): Buf =
    case+ domain of
    | OtSubstitution() => ot_fixture_words(
            "0010 0004 0002 0004 000B 000C 0001 0001 000E 0001 0001 000F 0001 0001 0010 0001 0001 0017 0001 0004 0018 0001 000B 0019 0001 0003 001C 0001 000D 001D 0001 000D 001F 0001 000D 0021 0001 000D 0023 0001 000D 0025 0001 000D 0026 0001 000D 0027 0001 0005"
        )
    | OtPositioning() => ot_fixture_words(
            "0018 0000 0001 0000 0001 0001 0000 0002 0001 0000 0003 0001 0000 0004 0001 0000 0005 0001 0000 0006 0001 0000 0007 0001 0000 0008 0001 0000 0009 0001 0000 000A 0001 0000 000B 0001 0000 000C 0001 0000 000D 0001 0000 000E 0001 0000 000F 0001 0000 0010 0001 0000 0011 0001 0000 0012 0001 0001 0013 0001 0001 0014 0001 0001 0015 0001 0001 0016 0001 0001 0017 0001 0001"
        )

fun expected{kind:int}(font: LayoutTestFont, domain: OtLayoutDomain(kind)): Buf =
    case+ font of
    | LayoutLatin() => latin(domain)
    | LayoutArabic() => arabic(domain)

fun owners{n:nat}{kind:int}{pn,pm,pf:nat} .<n>. (
    n: int(n),
    p: !OtStagePlanAt(kind, pn, pm, pf),
    b: !Buf,
    i: int,
    j: int,
    cursor: int,
    acc: Nat
): Nat =
    if n = 0 then
        acc
    else let
        val mismatch = ine(probe_owner(p, i, j), ot_fixture_read16(b, cursor))
    in
        owners(n - 1, p, b, i, (j + 1), (cursor + 2), (acc + test_miss(~(mismatch))))
    end

fun rows{n:nat}{kind:int}{pn,pm,pf:nat} .<n>. (
    n: int(n),
    p: !OtStagePlanAt(kind, pn, pm, pf),
    b: !Buf,
    i: int,
    cursor: int,
    acc: Nat
): Nat =
    if n = 0 then
        acc
    else let
        val lookup = ot_fixture_read16(b, cursor)
        val size = ot_fixture_read16(b, (cursor + 2))
        val start = (cursor + 4)
        val rest = (start + (size * 2))
        val error = (
            if ine(probe_lookup(p, i), lookup) orelse ine(probe_count(p, i), size) then
                1
            else (let
                val n = airlock_int(size)
            in
                if n >= 0 then
                    owners(n, p, b, i, 0, start, 0)
                else
                    1
            end)
        ): Nat
    in
        rows(n - 1, p, b, (i + 1), rest, (acc + error))
    end

implement layout_font_plan_check(p, font, domain) = let
    val b = expected(font, domain)
    val count = ot_fixture_read16(b, 0)
    val rowCount = airlock_int(count)
    val errors: Nat =
        if ine(ot_plan_lookup_count(p), count) then
            1
        else if rowCount >= 0 then
            rows(rowCount, p, b, 0, 2, 0)
        else
            1
    val () = buf_free(b)
in
    errors
end

implement layout_font_script(font) =
    case+ font of
    | LayoutLatin() => layout_tag("latn")
    | LayoutArabic() => layout_tag("arab")
