#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"
#include "foundation/arith_strict.hats"

implement glyph_substitution_event_fault(status) =
    @{kind = SubFault(), depth = 0, status = status, next = ~1, matched = false}

implement glyph_substitution_event_continue(depth) =
    @{kind = SubContinue(), depth = depth, status = GlyphPassApplied(), next = ~1, matched = false}

implement glyph_substitution_event_done(depth, next, matched) =
    if depth = 0 then
        @{
            kind = SubReturned(),
            depth = 0,
            status = GlyphPassApplied(),
            next = next,
            matched = matched
        }
    else
        glyph_substitution_event_continue(depth - 1)
