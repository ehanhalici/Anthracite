#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn single{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount
):<1> OtSubstitutionGraphEntryRead(nb) =
    case+ ot_single_lookup_parse_bound(b, h.span, glyphs) of
    | ~SingleLookupBoundRejected(e) => SubGraphEntryRejected(e)
    | ~SingleLookupBoundAccepted(t) => SubGraphEntryAccepted(SubstitutionGraphSingle(h, t))

fn multiple{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount
):<1> OtSubstitutionGraphEntryRead(nb) =
    case+ ot_multiple_lookup_parse_bound(b, h.span, glyphs) of
    | ~SequenceLookupBoundRejected(e) => SubGraphEntryRejected(e)
    | ~SequenceLookupBoundAccepted(t) => SubGraphEntryAccepted(SubstitutionGraphMultiple(h, t))

fn alternate{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount
):<1> OtSubstitutionGraphEntryRead(nb) =
    case+ ot_sequence_lookup_parse_bound(b, h.span, glyphs, GsubAlternate()) of
    | ~SequenceLookupBoundRejected(e) => SubGraphEntryRejected(e)
    | ~SequenceLookupBoundAccepted(t) => SubGraphEntryAccepted(SubstitutionGraphAlternate(h, t))

fn ligature{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount
):<1> OtSubstitutionGraphEntryRead(nb) =
    case+ ot_ligation_lookup_parse_bound(b, h.span, glyphs) of
    | ~LigationLookupBoundRejected(e) => SubGraphEntryRejected(e)
    | ~LigationLookupBoundAccepted(t) => SubGraphEntryAccepted(SubstitutionGraphLigature(h, t))

fn reverse{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount
):<1> OtSubstitutionGraphEntryRead(nb) =
    case+ ot_reverse_lookup_parse_bound(b, h.span, glyphs) of
    | ~ReverseLookupBoundRejected(e) => SubGraphEntryRejected(e)
    | ~ReverseLookupBoundAccepted(t) => SubGraphEntryAccepted(SubstitutionGraphReverse(h, t))

implement ot_substitution_direct(b, h, glyphs, a) =
    case+ a of
    | SubSingle() => single(b, h, glyphs)
    | SubMultiple() => multiple(b, h, glyphs)
    | SubAlternate() => alternate(b, h, glyphs)
    | SubLigature() => ligature(b, h, glyphs)
    | SubReverse() => reverse(b, h, glyphs)
    | SubExtension() => reverse(b, h, glyphs) (* Empty extension: no action, no payload. *)
    | SubContext() => SubGraphEntryRejected(ot_error(OtUnsupported(), h.span))
    | SubChained() => SubGraphEntryRejected(ot_error(OtUnsupported(), h.span))
