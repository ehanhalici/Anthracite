#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_header.sats"
#include "foundation/arith_strict.hats"

fn sets{n,o,l,h:nat | o + l <= n; o + l <= SZ_MAX; 2 <= h; h <= 12}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    lookups: int,
    mode: OtContextMode,
    encoding: OtContextEncoding,
    header: int(h)
):<1> OtContextHeaderRead(n) =
    if s.length < header then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, header - 2)
        val floor = header + 2 * count
    in
        if floor > s.length then
            ContextHeaderRejected(ot_error(OtBounds(), s))
        else let
            var info: OtContextInfoOf(n) = ot_context_info(
                bufn_capacity(b),
                s,
                mode,
                encoding,
                header,
                count,
                floor,
                glyphs,
                lookups,
                ot_context_empty_pattern{n,o,l}(s)
            )
        in
            case+ encoding of
            | ContextClasses() => ot_context_classes(b, s, info)
            | ContextGlyphs() => ContextHeaderAccepted(info)
            | ContextCoverages() => ContextHeaderRejected(ot_error(OtFormat(), s))
        end
    end

fn classes_header(mode: OtContextMode):<> [h:nat | h == 8 || h == 12] int(h) =
    case+ mode of
    | ContextPlain() => 8
    | ContextChained() => 12

implement ot_context_header_parse{n,o,l}(b, s, glyphs, lookups, mode) =
    if s.length < 2 then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        ContextHeaderRejected(ot_error(OtGlyphDomain(), s))
    else if ilt(lookups, 0) orelse igt(lookups, WORD16_MAX_VALUE) then
        ContextHeaderRejected(ot_error(OtReference(), s))
    else
        case+ ot_u16_at(b, s, 0) of
        | 1 => sets(b, s, glyphs, lookups, mode, ContextGlyphs(), 6)
        | 2 => sets(b, s, glyphs, lookups, mode, ContextClasses(), classes_header(mode))
        | 3 => ot_context_direct(b, s, glyphs, lookups, mode)
        | _ => ContextHeaderRejected(ot_error(OtFormat(), s))
