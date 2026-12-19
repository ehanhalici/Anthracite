#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"

fn context():<> OtContextMatch(1) =
    @{
        domain = OtSubstitution(),
        matched = false,
        inputCount = 0,
        actions = @{offset = 0, length = 0},
        actionCount = 0,
        rule = 0
    }

implement glyph_substitution_done(status, next, matched, insertion) =
    @{
        kind = SubstitutionDone(),
        status = status,
        next = next,
        matched = matched,
        context = context(),
        chain = glyph_context_chain_empty(),
        insertion = insertion
    }

implement glyph_substitution_unchanged(next) =
    glyph_substitution_done(GlyphPassApplied(), next, false, @{node = ~1, first = 0, added = 0})

implement glyph_substitution_fault(status) =
    glyph_substitution_done(status, ~1, false, @{node = ~1, first = 0, added = 0})

implement glyph_substitution_edit_status(status) =
    case+ status of
    | GlyphUpdated() => GlyphPassApplied()
    | GlyphUnchanged() => GlyphPassApplied()
    | GlyphCapacity() => GlyphPassCapacity()
    | GlyphNode() => GlyphPassReference()
    | GlyphDomain() => GlyphPassDomain()
    | GlyphSource() => GlyphPassReference()
    | GlyphOrder() => GlyphPassReference()
    | GlyphAssociationError() => GlyphPassReference()
    | GlyphOverflow() => GlyphPassCapacity()

(* Vacant is only the transient placeholder of an array_exch loan; it has no header and is reported as vacant. *)
fn present(h: OtLookupInfo(1)):<> GlyphSubstitutionEntryInfo = @{vacant = false, header = h}

implement glyph_substitution_entry_info(e) =
    case+ e of
    | SubstitutionGraphSingle(h, t) => present(h)
    | SubstitutionGraphMultiple(h, t) => present(h)
    | SubstitutionGraphAlternate(h, t) => present(h)
    | SubstitutionGraphLigature(h, t) => present(h)
    | SubstitutionGraphReverse(h, t) => present(h)
    | SubstitutionGraphContext(h, t) => present(h)
    | SubstitutionGraphVacant() => @{
            vacant = true,
            header = @{
                span = @{offset = 0, length = 0},
                action = SubSingle(),
                flags = @{
                    rtl = false,
                    ignoreBase = false,
                    ignoreLigature = false,
                    ignoreMarks = false,
                    useMarkSet = false,
                    attachment = 0
                },
                count = 0,
                markSet = 0
            }
        }
