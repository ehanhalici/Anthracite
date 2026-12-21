#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"

fn cache{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    h: OtSingleHeader,
    glyphs: int(g)
):<1> OtSingleLookupBoundRead(nb) =
    case+ ot_single_tables_read(b, h, glyphs) of
    | ~SingleTablesRejected(e) => SingleLookupBoundRejected(e)
    | ~SingleTablesAccepted(tables) =>
        SingleLookupBoundAccepted(OtSingleLookupAt(h, glyphs, tables))

fn checked{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    h: OtSingleHeader,
    glyphs: int(g)
):<1> OtSingleLookupBoundRead(nb) =
    case+ h.envelope of
    | SingleDirect() => cache(b, h, glyphs)
    | SingleExtended() =>
        case+ ot_extension_lookup_validate(b, h.span, OtSubstitution(), h.count, h.floor) of
        | ~Some_vt(e) => SingleLookupBoundRejected(e)
        | ~None_vt() => cache(b, h, glyphs)

implement ot_single_lookup_parse_bound(b, s, glyphs) =
    case+ ot_single_header_parse(b, s) of
    | ~SingleHeaderRejected(e) => SingleLookupBoundRejected(e)
    | ~SingleHeaderAccepted(h) => checked(b, h, glyphs)
