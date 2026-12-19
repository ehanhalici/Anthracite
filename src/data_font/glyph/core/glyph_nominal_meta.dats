#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
#include "foundation/arith_strict.hats"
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

(* Per scalar: the furthest end so far. A scalar end is a natural by the type of scalar_end_at. *)
fun extent{c,n,i:nat | i + n <= c; 4 * c <= SZ_MAX} .<n>. (
    left: int(n),
    text: !ScalarTextOf(c),
    i: int(i),
    limit: [r:nat] int(r)
):<1> [r:nat] int(r) =
    if left = 0 then
        limit
    else let
        val e = scalar_end_at(text, i)
    in
        extent(left - 1, text, i + 1, if e > limit then e else limit)
    end

implement glyph_nominal_source_extent(text) = extent(scalar_count(text), text, 0, 0)
