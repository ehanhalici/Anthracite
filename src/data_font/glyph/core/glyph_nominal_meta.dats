#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_font/glyph/core/glyph_nominal_work.sats"

implement glyph_nominal_meta{k}(meta, count) =
    @{
        used = count,
        live = count,
        head = if count = 0 then ~1 else 0,
        tail = count - 1,
        font = meta.font,
        glyphs = meta.glyphs,
        sourceLength = meta.sourceLength,
        nextLigature = meta.nextLigature,
        properties = meta.properties
    }

(* Per scalar: a negative end is not mapped to anything; the walk stops with ~1. *)
fun extent{c,n,i:nat | i + n <= c} .<n>. (
    left: int(n),
    text: !ScalarTextOf(c),
    i: int(i),
    limit: [r:int | r >= ~1] int(r)
): [r:int | r >= ~1] int(r) =
    if limit < 0 then
        limit
    else if left = 0 then
        limit
    else let
        val e = airlock_int(scalar_end_at(text, i))
    in
        if e < 0 then
            ~1
        else
            extent(left - 1, text, i + 1, if e > limit then e else limit)
    end

implement glyph_nominal_source_extent(text) = extent(scalar_count(text), text, 0, 0)
