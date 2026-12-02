#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/core/glyph_expansion_types.sats"
staload "data_font/glyph/core/glyph_expansion_work.sats"

fun empty(): GlyphExpansion =
    @{node = ~1, view = @{matched = false, span = @{offset = 0, length = 0}, count = 0}}

implement glyph_expansion_make{n}(count) = let
    val rows = mem_array_make_elt<GlyphExpansion>(g1int2uint_int_size(count), empty())
in
    GlyphExpansionPlan{n}{0}{0}(rows, count, count, 0, count)
end

implement glyph_expansion_append{n,i}(plan, entry) = let
    val+ ~GlyphExpansionPlan{n}{i}{m}{l}(rows, count, rest, added, unmatched) = plan
    val () = arrayptr_set_at<GlyphExpansion>(rows, g1int2uint_int_size(count - rest), entry)
    val view = entry.view
in
    if view.matched then
        GlyphExpansionPlan{n}{i + 1}{m + 1}(
            rows,
            count,
            rest - 1,
            iadd(added, view.count - 1),
            unmatched - 1
        )
    else
        GlyphExpansionPlan{n}{i + 1}{m}(rows, count, rest - 1, added, unmatched)
end

implement glyph_expansion_get(plan, index) = let
    val+ GlyphExpansionPlan(rows, count, rest, added, unmatched) = plan
in
    arrayptr_get_at<GlyphExpansion>(rows, g1int2uint_int_size(index))
end

implement glyph_expansion_dispose(plan) = let
    val+ ~GlyphExpansionPlan(rows, count, rest, added, unmatched) = plan
in
    mem_array_free(rows, i2sz(count))
end
