#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"

fun cache{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtSingleHeader,
    glyphs: int(g)
): OtSingleLookupBoundRead(nb) =
    case+ ot_single_tables_read(b, h, glyphs) of
    | ~SingleTablesRejected(e) => SingleLookupBoundRejected(e)
    | ~SingleTablesAccepted(tables) =>
        SingleLookupBoundAccepted(OtSingleLookupAt(h, glyphs, tables))

fun checked{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtSingleHeader,
    glyphs: int(g)
): OtSingleLookupBoundRead(nb) =
    case+ h.envelope of
    | SingleDirect() => cache(b, h, glyphs)
    | SingleExtended() =>
        case+ ot_extension_lookup_validate(b, h.span, OtSubstitution(), h.count, h.floor) of
        | ~Some_vt(e) => SingleLookupBoundRejected(e)
        | ~None_vt() => cache(b, h, glyphs)

implement ot_single_lookup_parse_bound(b, s, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        SingleLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () =
                    println!("event=single_lookup_parse status=rejected reason=negative_glyphs")
            in
                SingleLookupBoundRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) =>
            case+ ot_single_header_parse(b, s) of
            | ~SingleHeaderRejected(e) => SingleLookupBoundRejected(e)
            | ~SingleHeaderAccepted(h) => checked(b, h, g)

implement ot_single_lookup_parse(b, s, glyphs) =
    case+ ot_single_lookup_parse_bound(b, s, glyphs) of
    | ~SingleLookupBoundRejected(e) => SingleLookupRejected(e)
    | ~SingleLookupBoundAccepted(lookup) =>
        SingleLookupAccepted(OtSingleLookup(bufn_capacity(b), lookup))
