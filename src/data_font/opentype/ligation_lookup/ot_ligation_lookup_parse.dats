#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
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

fun finished{m,n,g:nat}(
    h: OtLookupInfo(1),
    glyphs: int(g),
    maximum: int,
    t: OtLigationTables(m, n, n)
): OtLigationLookupBoundRead(m) =
    case+ nat_ix(maximum) of
    | ~Some_vt(m) => LigationLookupBoundAccepted(OtLigationLookupAt(h, glyphs, m, t))
    | ~None_vt() => let
            val () = println!("event=ligation_lookup_parse status=rejected reason=negative_maximum")
            val () = ot_ligation_tables_dispose(t)
        in
            LigationLookupBoundRejected(ot_error(OtBounds(), h.span))
        end

fun cache{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g)
): OtLigationLookupBoundRead(nb) = let
    var maximum: int = 0
in
    case+ ot_ligation_tables_read(b, h, glyphs, maximum) of
    | ~LigationTablesRejected(e) => LigationLookupBoundRejected(e)
    | ~LigationTablesAccepted(t) => finished(h, glyphs, maximum, t)
end

fun checked{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g)
): OtLigationLookupBoundRead(nb) =
    case+ ot_lookup_extension_validate(b, h.span, h.action, h.count, ot_lookup_header_floor(h)) of
    | ~Some_vt(e) => LigationLookupBoundRejected(e)
    | ~None_vt() => cache(b, h, glyphs)

fun selected{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g)
): OtLigationLookupBoundRead(nb) =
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
    if not(ot_glyph_domain_valid(glyphs)) then
        LigationLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () =
                    println!("event=ligation_lookup_parse status=rejected reason=negative_glyphs")
            in
                LigationLookupBoundRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) =>
            case+ ot_lookup_header_parse(b, s, OtSubstitution()) of
            | ~LookupHeaderRejected(e) => LigationLookupBoundRejected(e)
            | ~LookupHeaderAccepted(h) => selected(b, h, g)

implement ot_ligation_lookup_parse(b, s, glyphs) =
    case+ ot_ligation_lookup_parse_bound(b, s, glyphs) of
    | ~LigationLookupBoundRejected(e) => LigationLookupRejected(e)
    | ~LigationLookupBoundAccepted(lookup) =>
        LigationLookupAccepted(OtLigationLookup(bufn_capacity(b), lookup))
