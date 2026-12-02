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
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_work.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup.sats"

fun cache{nb:nat}{g:nat}(b: !BufN(nb), h: OtLookupInfo(2), glyphs: int(g)): OtPositionLookupRead =
    case+ ot_position_tables_read(b, h, glyphs) of
    | ~PositionTablesRejected(e) => PositionLookupRejected(e)
    | ~PositionTablesAccepted(t) => let
            val action = ot_position_tables_action(t, h.action)
        in
            PositionLookupAccepted(OtPositionLookup(h, action, glyphs, t))
        end

fun extensions{nb:nat}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: int(g)
): OtPositionLookupRead =
    case+ ot_lookup_extension_validate(b, h.span, h.action, h.count, ot_lookup_header_floor(h)) of
    | ~Some_vt(e) => PositionLookupRejected(e)
    | ~None_vt() => cache(b, h, glyphs)

fun checked{nb:nat}{g:nat}(b: !BufN(nb), h: OtLookupInfo(2), glyphs: int(g)): OtPositionLookupRead =
    case+ h.action of
    | PosContext() => PositionLookupRejected(ot_error(OtUnsupported(), h.span))
    | PosChained() => PositionLookupRejected(ot_error(OtUnsupported(), h.span))
    | PosSingle() => extensions(b, h, glyphs)
    | PosPair() => extensions(b, h, glyphs)
    | PosCursive() => extensions(b, h, glyphs)
    | PosMarkBase() => extensions(b, h, glyphs)
    | PosMarkLigature() => extensions(b, h, glyphs)
    | PosMarkMark() => extensions(b, h, glyphs)
    | PosExtension() => extensions(b, h, glyphs)

implement ot_position_lookup_parse(b, s, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        PositionLookupRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () =
                    println!("event=position_lookup_parse status=rejected reason=negative_glyphs")
            in
                PositionLookupRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) =>
            case+ ot_lookup_header_parse(b, s, OtPositioning()) of
            | ~LookupHeaderRejected(e) => PositionLookupRejected(e)
            | ~LookupHeaderAccepted(h) => checked(b, h, g)
