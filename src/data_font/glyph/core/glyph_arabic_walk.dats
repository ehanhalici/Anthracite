#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_text/arabic/joining/arabic_join.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_arabic_work.sats"

(* A nominal run (phase 0) only grows by appends, so its logical order is the storage order: the walk visits the
   storage slots 0..n-1 (n is the storage's static node count) and skips the ones that hold no live node. *)
fn previous{n:nat}(advance: ArabicAdvance, old: GlyphLink(n), node: GlyphNode(n)):<> GlyphLink(n) =
    case+ advance of
    | RetainPrevious() => old
    | ReplacePrevious() => node

fn joined{n:nat}(
    map: !PropertyMap(3),
    plan: !ArabicMaskPlan,
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    prior: GlyphLink(n),
    state: ArabicJoinState
):<1> @(GlyphLink(n), ArabicJoinState) = let
    val core = glyph_storage_core(s, node)
    val step = arabic_join_step(state, arabic_joining(map, core.scalar))
    val () = glyph_arabic_form(s, node, step.current, plan)
    val () = glyph_arabic_promote(s, prior, step.previous, plan)
in
    @(previous{n}(step.advance, prior, node), step.state)
end

(* The node of the step with left slots still to visit is n - left: a subtraction of naturals, so no
   index is ever incremented. *)
fun walk{n,m:nat | m <= n} .<m>. (
    left: int(m),
    count: int(n),
    map: !PropertyMap(3),
    plan: !ArabicMaskPlan,
    s: !GlyphStorage(n),
    context: ArabicContext,
    prior: GlyphLink(n),
    state: ArabicJoinState
):<1> void =
    if left = 0 then
        glyph_arabic_promote(s, prior, arabic_join_end(state, context.after), plan)
    else let
        val node = count - left
        val links = glyph_storage_links(s, node)
    in
        case+ links.life of
        | GlyphLive() => let
                val next = joined(map, plan, s, node, prior, state)
            in
                walk(left - 1, count, map, plan, s, context, next.0, next.1)
            end
        | GlyphVacant() => walk(left - 1, count, map, plan, s, context, prior, state)
        | GlyphRemoved() => walk(left - 1, count, map, plan, s, context, prior, state)
    end

implement glyph_arabic_walk(map, plan, context, s, meta) = let
    val count = glyph_storage_count(s)
in
    walk(count, count, map, plan, s, context, ~1, arabic_join_start(context.before))
end
