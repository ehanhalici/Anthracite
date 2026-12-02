#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_expansion_types.sats"
staload "data_font/glyph/core/glyph_expansion_work.sats"

(* The row of the step with left rows still to visit is p - left. *)
fun commit{nb:nat}{n,p,k:nat | k <= p} .<k>. (
    left: int(k),
    count: int(p),
    b: !BufN(nb),
    plan: !GlyphExpansionPlan(p, p),
    s: !GlyphStorage(n),
    meta: GlyphRunMeta
): GlyphMetaOutcome =
    if left = 0 then
        MetaUpdated(meta)
    else let
        val entry = glyph_expansion_get(plan, count - left)
    in
        if not(entry.view.matched) then
            commit(left - 1, count, b, plan, s, meta)
        else let
            var mm: GlyphRunMeta = meta
        in
            case+ glyph_expansion_replace(s, mm, entry.node, b, entry.view) of
            | ~MetaUpdated(next) => commit(left - 1, count, b, plan, s, next)
            | ~MetaRejected() => MetaRejected()
        end
    end

implement glyph_expansion_commit(b, plan, s, meta) = let
    val+ GlyphExpansionPlan(rows, count, rest, added, unmatched) = plan
in
    commit(count, count, b, plan, s, meta)
end
