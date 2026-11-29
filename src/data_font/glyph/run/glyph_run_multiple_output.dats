#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

fun valid{c,r,i:nat | 4 * (i + r) <= c} .<r>. (
    left: int(r),
    meta: &GlyphRunMeta,
    output: !BufN(c),
    index: int(i)
): bool =
    if left = 0 then
        true
    else if not(glyph_run_glyph(meta, bufn_get32(output, index))) then
        false
    else
        valid(left - 1, meta, output, index + 1)

implement glyph_run_outputs(meta, output, count) = valid(count, meta, output, 0)

fun insert{n,c,k,r,u:nat}{i:pos | 4 * k <= c; i + r <= k; u + k - 1 <= n} .<r>. (
    remaining: int(r),
    s: !GlyphStorage(n),
    core: &GlyphCore,
    start: int(u),
    previous: GlyphLink(n),
    next: GlyphLink(n),
    output: !BufN(c),
    index: int(i),
    count: int(k)
): GlyphLink(n) =
    if remaining = 0 then
        previous
    else let
        val node = start + (index - 1)
        var nc: GlyphCore = glyph_run_multiple_core(core, bufn_get32(output, index), index, count)
        val () = glyph_run_initial(s, node, nc, previous, next)
        val () = glyph_run_next(s, previous, node)
    in
        insert(remaining - 1, s, core, start, node, next, output, index + 1, count)
    end

implement glyph_run_insert(s, core, start, node, next, output, count) =
    insert(count - 1, s, core, start, node, next, output, 1, count)
