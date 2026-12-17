#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "foundation/work_tally.sats"

implement work_tally_zero() =
    @{
        wrap_builds = 0u,
        wrap_lines = 0u,
        paint_rows = 0u,
        embed_hits = 0u,
        embed_misses = 0u,
        media_index_builds = 0u
    }

implement work_tally_count(t, k) =
    case+ k of
    | CountWrapBuilds() => @{
            wrap_builds = t.wrap_builds + 1u,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds
        }
    | CountWrapLines() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines + 1u,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds
        }
    | CountPaintRows() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows + 1u,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds
        }
    | CountEmbedHits() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits + 1u,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds
        }
    | CountEmbedMisses() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses + 1u,
            media_index_builds = t.media_index_builds
        }
    | CountMediaIndexBuilds() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds + 1u
        }
