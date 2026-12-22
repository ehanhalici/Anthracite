#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "foundation/arith.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

(* clamp: a mark's component inside a ligature is a sum of component counts, one less than which may
   pass either end of 0 .. GLYPH_COMPONENT_LIMIT; it counts as the nearest end *)
implement glyph_components_of(v) =
    if v < 0 then
        0
    else if v > GLYPH_COMPONENT_LIMIT then
        GLYPH_COMPONENT_LIMIT
    else
        v

implement glyph_component_weight(core) =
    case+ core.association of
    | Unassociated() => 1
    | LigatureMark() => 1
    | LigatureOwner() => core.components
    | LigatureForward() => 1

(* clamp: glyph_run_selection stops a node at GLYPH_COMPONENT_LIMIT components; a sum stops there too *)
implement glyph_components_sum(a, b) =
    if a + b <= GLYPH_COMPONENT_LIMIT then
        a + b
    else
        GLYPH_COMPONENT_LIMIT

(* clamp: SZ_MAX of anything (rows, matches, generations) cannot be held in memory; a count stops there *)
implement glyph_count_sum(a, b) =
    if a + b <= SZ_MAX_VALUE then
        a + b
    else
        SZ_MAX_VALUE

implement glyph_run_expansion_meta(meta, node, last, added) =
    @{
        used = glyph_count_sum(meta.used, added),
        live = glyph_count_sum(meta.live, added),
        head = meta.head,
        tail = if meta.tail = node then last else meta.tail,
        font = meta.font,
        glyphs = meta.glyphs,
        sourceLength = meta.sourceLength,
        nextLigature = meta.nextLigature,
        properties = meta.properties
    }

(* The counters of a run that grew by the row node, which is linked last. The sums are not proven: that
   live <= used < n is an invariant of the run, not a fact of GlyphRunMeta. *)
implement glyph_run_meta_appended(meta, node, properties) =
    @{
        used = glyph_count_sum(meta.used, 1),
        live = glyph_count_sum(meta.live, 1),
        head = if meta.head < 0 then node else meta.head,
        tail = node,
        font = meta.font,
        glyphs = meta.glyphs,
        sourceLength = meta.sourceLength,
        nextLigature = meta.nextLigature,
        properties = properties
    }
