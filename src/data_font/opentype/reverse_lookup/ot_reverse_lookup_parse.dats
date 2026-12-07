#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"

fun cache{nb:nat}(b: !BufN(nb), h: OtLookupInfo(1), glyphs: int): OtReverseLookupBoundRead(nb) = let
    var limits: OtContextLimits = @{back = 0, input = 1, look = 0}
in
    case+ ot_reverse_slots_read(b, h, glyphs, limits) of
    | ~ReverseSlotsRejected(e) => ReverseLookupBoundRejected(e)
    | ~ReverseSlotsAccepted(t) =>
        ReverseLookupBoundAccepted(OtReverseLookupAt(h, glyphs, limits, t))
end

fun checked{nb:nat}(b: !BufN(nb), h: OtLookupInfo(1), glyphs: int): OtReverseLookupBoundRead(nb) =
    case+ ot_lookup_extension_validate(b, h.span, h.action, h.count, ot_lookup_header_floor(h)) of
    | ~Some_vt(e) => ReverseLookupBoundRejected(e)
    | ~None_vt() => cache(b, h, glyphs)

fun selected{nb:nat}(b: !BufN(nb), h: OtLookupInfo(1), glyphs: int): OtReverseLookupBoundRead(nb) =
    case+ h.action of
    | SubReverse() => checked(b, h, glyphs)
    | SubExtension() => checked(b, h, glyphs)
    | SubSingle() => ReverseLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubMultiple() => ReverseLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubAlternate() => ReverseLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubLigature() => ReverseLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubContext() => ReverseLookupBoundRejected(ot_error(OtUnsupported(), h.span))
    | SubChained() => ReverseLookupBoundRejected(ot_error(OtUnsupported(), h.span))

implement ot_reverse_lookup_parse_bound(b, s, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        ReverseLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ ot_lookup_header_parse(b, s, OtSubstitution()) of
        | ~LookupHeaderRejected(e) => ReverseLookupBoundRejected(e)
        | ~LookupHeaderAccepted(h) => selected(b, h, glyphs)

implement ot_reverse_lookup_parse(b, s, glyphs) =
    case+ ot_reverse_lookup_parse_bound(b, s, glyphs) of
    | ~ReverseLookupBoundRejected(e) => ReverseLookupRejected(e)
    | ~ReverseLookupBoundAccepted(lookup) =>
        ReverseLookupAccepted(OtReverseLookup(bufn_capacity(b), lookup))
