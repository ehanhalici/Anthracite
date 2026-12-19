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
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_work.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup.sats"

fn cache{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: int(g)
):<1> OtPositionLookupBoundRead(nb) =
    case+ ot_position_tables_read(b, h, glyphs) of
    | ~PositionTablesRejected(e) => PositionLookupBoundRejected(e)
    | ~PositionTablesAccepted(t) => let
            val action = ot_position_tables_action(t, h.action)
        in
            PositionLookupBoundAccepted(OtPositionLookupAt(h, action, glyphs, t))
        end

fn extensions{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: int(g)
):<1> OtPositionLookupBoundRead(nb) =
    case+ ot_lookup_extension_validate(b, h.span, h.action, h.count, ot_lookup_header_floor(h)) of
    | ~Some_vt(e) => PositionLookupBoundRejected(e)
    | ~None_vt() => cache(b, h, glyphs)

fn checked{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: int(g)
):<1> OtPositionLookupBoundRead(nb) =
    case+ h.action of
    | PosContext() => PositionLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | PosChained() => PositionLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | PosSingle() => extensions(b, h, glyphs)
    | PosPair() => extensions(b, h, glyphs)
    | PosCursive() => extensions(b, h, glyphs)
    | PosMarkBase() => extensions(b, h, glyphs)
    | PosMarkLigature() => extensions(b, h, glyphs)
    | PosMarkMark() => extensions(b, h, glyphs)
    | PosExtension() => extensions(b, h, glyphs)

implement ot_position_lookup_parse_bound{nb}(b, s, glyphs) = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g < 1 then
        PositionLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ ot_lookup_header_parse(b, s, OtPositioning()) of
        | ~LookupHeaderRejected(e) => PositionLookupBoundRejected(e)
        | ~LookupHeaderAccepted(h) => checked(b, h, g)
end

(* The box carries the image length the lookup was bound to. *)
implement ot_position_lookup_parse(b, s, glyphs) =
    case+ ot_position_lookup_parse_bound(b, s, glyphs) of
    | ~PositionLookupBoundRejected(e) => PositionLookupRejected(e)
    | ~PositionLookupBoundAccepted(t) =>
        PositionLookupAccepted(OtPositionLookup(bufn_capacity(b), t))
