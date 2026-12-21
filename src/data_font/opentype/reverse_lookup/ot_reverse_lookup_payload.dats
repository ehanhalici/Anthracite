#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"

fn parsed{nb:nat}(b: !BufN(nb), s: OtSpan, glyphs: OtGlyphCount):<1> OtReverseSlotBoundRead(nb) =
    case+ gsub_reverse_parse_bound(b, s, glyphs) of
    | ~ReverseBoundRejected(e) => ReverseSlotBoundRejected(e)
    | ~ReverseBoundAccepted(t) => ReverseSlotBoundAccepted(ReverseSlotAt(t))

fn direct{nb:nat}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: OtGlyphCount,
    a: OtLookupKind(1)
):<1> OtReverseSlotBoundRead(nb) =
    case+ a of
    | SubReverse() => parsed(b, s, glyphs)
    | SubSingle() => ReverseSlotBoundRejected(ot_error(OtUnsupported(), s))
    | SubMultiple() => ReverseSlotBoundRejected(ot_error(OtUnsupported(), s))
    | SubAlternate() => ReverseSlotBoundRejected(ot_error(OtUnsupported(), s))
    | SubLigature() => ReverseSlotBoundRejected(ot_error(OtUnsupported(), s))
    | SubContext() => ReverseSlotBoundRejected(ot_error(OtUnsupported(), s))
    | SubChained() => ReverseSlotBoundRejected(ot_error(OtUnsupported(), s))
    | SubExtension() => ReverseSlotBoundRejected(ot_error(OtUnsupported(), s))

fn resolved{nb:nat}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: OtGlyphCount,
    a: OtLookupKind(1)
):<1> OtReverseSlotBoundRead(nb) =
    case+ a of
    | SubExtension() => (
            case+ ot_extension_parse(b, s, OtSubstitution()) of
            | ~ExtensionRejected(e) => ReverseSlotBoundRejected(e)
            | ~ExtensionAccepted(t) => direct(b, t.span, glyphs, t.action)
        )
    | SubReverse() => direct(b, s, glyphs, a)
    | SubSingle() => direct(b, s, glyphs, a)
    | SubMultiple() => direct(b, s, glyphs, a)
    | SubAlternate() => direct(b, s, glyphs, a)
    | SubLigature() => direct(b, s, glyphs, a)
    | SubContext() => direct(b, s, glyphs, a)
    | SubChained() => direct(b, s, glyphs, a)

implement ot_reverse_slot_parse_bound(b, h, glyphs, index) = let
    val child = ot_lookup_subtable_child_in(b, h.span, ot_lookup_header_floor(h), index)
in
    case+ child.kind of
    | ChildPresent() => resolved(b, child.span, glyphs, h.action)
    | ChildMissing() => ReverseSlotBoundRejected(ot_error(OtBounds(), h.span))
    | ChildInvalid() => ReverseSlotBoundRejected(ot_error(OtBounds(), h.span))
end
