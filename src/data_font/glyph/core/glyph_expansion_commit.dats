#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_expansion_types.sats"
staload "data_font/glyph/core/glyph_expansion_work.sats"

fun commit{nb:nat}{n,p,i,k:nat | i + k == p} .<k>. (
    left: int(k),
    b: !BufN(nb),
    plan: !GlyphExpansionPlan(p, p),
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    index: int(i)
): GlyphMetaOutcome =
    if left = 0 then
        MetaUpdated(meta)
    else let
        val entry = glyph_expansion_get(plan, index)
    in
        if not(entry.view.matched) then
            commit(left - 1, b, plan, s, meta, index + 1)
        else let
            var mm: GlyphRunMeta = meta
        in
            case+ glyph_expansion_replace(s, mm, entry.node, b, entry.view) of
            | ~MetaUpdated(next) => commit(left - 1, b, plan, s, next, index + 1)
            | ~MetaRejected() => MetaRejected()
        end
    end

implement glyph_expansion_commit(b, plan, s, meta) = let
    val+ GlyphExpansionPlan(rows, count, filled, added, matches) = plan
in
    commit(count, b, plan, s, meta, 0)
end
