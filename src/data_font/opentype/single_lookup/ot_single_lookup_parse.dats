#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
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

fun cache{nb:nat}{g:nat | g <= 65535}(
    b: !BufN(nb),
    h: OtSingleHeader,
    glyphs: int(g)
): OtSingleLookupBoundRead(nb) =
    case+ ot_single_tables_read(b, h, glyphs) of
    | ~SingleTablesRejected(e) => SingleLookupBoundRejected(e)
    | ~SingleTablesAccepted(tables) =>
        SingleLookupBoundAccepted(OtSingleLookupAt(h, glyphs, tables))

fun checked{nb:nat}{g:nat | g <= 65535}(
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
    case+ ot_single_header_parse(b, s) of
    | ~SingleHeaderRejected(e) => SingleLookupBoundRejected(e)
    | ~SingleHeaderAccepted(h) => checked(b, h, glyphs)

(* The glyph domain, a uint16 above zero, as a static fact of the count. *)
fun domain{nb:nat}{g:nat}(b: !BufN(nb), s: OtSpan, g: int(g)): OtSingleLookupBoundRead(nb) =
    if g > 0 then
        if g <= 65535 then
            ot_single_lookup_parse_bound(b, s, g)
        else
            SingleLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        SingleLookupBoundRejected(ot_error(OtGlyphDomain(), s))

(* The one lift of the plain glyph count of this face; the missing fact is a caller (the substitution
   graph) that keeps the count as a natural number. A negative count is a glyph-domain rejection. *)
fun lifted{nb:nat}(b: !BufN(nb), s: OtSpan, glyphs: int): OtSingleLookupBoundRead(nb) =
    case+ nat_ix(glyphs) of
    | ~None_vt() => SingleLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    | ~Some_vt(g) => domain(b, s, g)

implement ot_single_lookup_parse(b, s, glyphs) =
    case+ lifted(b, s, glyphs) of
    | ~SingleLookupBoundRejected(e) => SingleLookupRejected(e)
    | ~SingleLookupBoundAccepted(lookup) =>
        SingleLookupAccepted(OtSingleLookup(bufn_capacity(b), lookup))
