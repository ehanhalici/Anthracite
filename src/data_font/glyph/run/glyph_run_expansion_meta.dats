#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

implement glyph_run_expansion_meta(meta, node, last, added) =
    @{
        used = meta.used + added,
        live = meta.live + added,
        head = meta.head,
        tail = if ieq(meta.tail, node) then last else meta.tail,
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
        used = meta.used + 1,
        live = meta.live + 1,
        head = if ilt(meta.head, 0) then node else meta.head,
        tail = node,
        font = meta.font,
        glyphs = meta.glyphs,
        sourceLength = meta.sourceLength,
        nextLigature = meta.nextLigature,
        properties = properties
    }
