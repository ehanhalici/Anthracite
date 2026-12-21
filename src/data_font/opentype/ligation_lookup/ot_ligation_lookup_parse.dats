#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup.sats"

fn finished{m,n,g:nat | n <= SZ_MAX; 0 < g; g <= 65535}(
    h: OtLookupInfo(1),
    glyphs: int(g),
    maximum: natLte(65535),
    t: OtLigationTables(m, n, n)
):<> OtLigationLookupBoundRead(m) =
    LigationLookupBoundAccepted(OtLigationLookupAt(h, glyphs, maximum, t))

fn cache{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g)
):<1> OtLigationLookupBoundRead(nb) = let
    var maximum: natLte(65535) = 0
in
    case+ ot_ligation_tables_read(b, h, glyphs, maximum) of
    | ~LigationTablesRejected(e) => LigationLookupBoundRejected(e)
    | ~LigationTablesAccepted(t) => finished(h, glyphs, maximum, t)
end

fn checked{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g)
):<1> OtLigationLookupBoundRead(nb) =
    case+ ot_lookup_extension_validate(b, h.span, h.action, h.count, ot_lookup_header_floor(h)) of
    | ~Some_vt(e) => LigationLookupBoundRejected(e)
    | ~None_vt() => cache(b, h, glyphs)

fn selected{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g)
):<1> OtLigationLookupBoundRead(nb) =
    case+ h.action of
    | SubLigature() => checked(b, h, glyphs)
    | SubExtension() => checked(b, h, glyphs)
    | SubSingle() => LigationLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubMultiple() => LigationLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubAlternate() => LigationLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubContext() => LigationLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubChained() => LigationLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubReverse() => LigationLookupBoundRejected(ot_error(OtUnsupported(), h.span))

implement ot_ligation_lookup_parse_bound(b, s, glyphs) =
    case+ ot_lookup_header_parse(b, s, OtSubstitution()) of
    | ~LookupHeaderRejected(e) => LigationLookupBoundRejected(e)
    | ~LookupHeaderAccepted(h) => selected(b, h, glyphs)
